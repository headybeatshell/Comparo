import Accelerate
import AVFoundation
import Foundation
import UIKit

/// Chop: cut a jam played to a click into blocks, then arrange the blocks on a grid of bars.
/// Non-destructive: the jam is never modified; the arrangement is only rendered on export.
@MainActor
final class ChopModel: ObservableObject {
    enum Mode { case cut, arrange }

    @Published private(set) var sessions: [ChopSession] = []
    @Published private(set) var currentId: String?
    @Published var mode: Mode = .cut {
        didSet { if mode != oldValue { stop(in: oldValue); loopBlock = nil } }
    }
    @Published private(set) var playing = false
    /// Cut view: playhead, in seconds of the file
    @Published private(set) var cutPos: Double = 0
    /// Arrange view: playhead, in seconds of the arrangement
    @Published private(set) var arrPos: Double = 0
    /// Start of a block being marked, in bars
    @Published private(set) var markStart: Double?
    /// Block played in a loop in the cut view
    @Published private(set) var loopBlock: String?
    /// Selected slot of the arrangement
    @Published var selected: Int?
    @Published private(set) var busy = false
    @Published var message = ""
    @Published var notice = ""

    static let folder = "Chop"
    let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    private var dataURL: URL { docs.appendingPathComponent("Chop - jams.json") }
    private var saveWork: DispatchWorkItem?
    private let io = DispatchQueue(label: "chop.save", qos: .utility)
    private let player = ChopPlayer()
    private var timer: Timer?
    private var taps: [Double] = []
    private static let lastKey = "chop.current"

    init() {
        load()
        if let id = UserDefaults.standard.string(forKey: Self.lastKey), sessions.contains(where: { $0.id == id }) {
            currentId = id
        }
        player.onInterrupted = { [weak self] in
            MainActor.assumeIsolated { self?.ended() }
        }
    }

    var current: ChopSession? { sessions.first { $0.id == currentId } }

    // MARK: - Persistence

    private func load() {
        guard let data = try? Data(contentsOf: dataURL) else { return }
        if let list = try? JSONDecoder().decode([ChopSession].self, from: data) { sessions = list }
        else { message = L("Le fichier des jams de Chop n’a pas pu être lu.") }
    }

    private func scheduleSave() {
        saveWork?.cancel()
        let snapshot = sessions, url = dataURL
        let work = DispatchWorkItem {
            let enc = JSONEncoder()
            enc.outputFormatting = [.prettyPrinted, .sortedKeys]
            guard let data = try? enc.encode(snapshot) else { return }
            try? data.write(to: url, options: .atomic)
        }
        saveWork = work
        io.asyncAfter(deadline: .now() + 0.4, execute: work)
    }

    func flush() {
        guard let work = saveWork else { return }
        saveWork = nil
        work.cancel()
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? enc.encode(sessions) { try? data.write(to: dataURL, options: .atomic) }
    }

    /// Changes the open jam. `replay`: the passages being played changed, so playback restarts from here.
    private func update(replay: Bool = false, _ change: (inout ChopSession) -> Void) {
        guard let i = sessions.firstIndex(where: { $0.id == currentId }) else { return }
        change(&sessions[i])
        sessions[i].updatedAt = NotesClock.now
        scheduleSave()
        if replay && playing { restart() }
    }

    func audioURL(_ s: ChopSession) -> URL? {
        let u = docs.appendingPathComponent(s.stored)
        return FileManager.default.fileExists(atPath: u.path) ? u : nil
    }

    // MARK: - Jams

    func open(_ id: String?) {
        stop()
        currentId = id
        mode = .cut
        cutPos = 0; arrPos = 0; markStart = nil; loopBlock = nil; selected = nil; notice = ""
        UserDefaults.standard.set(id, forKey: Self.lastKey)
    }

    func close() { open(nil) }

    func delete(_ id: String) {
        guard let s = sessions.first(where: { $0.id == id }) else { return }
        if currentId == id { open(nil) }
        if let u = audioURL(s) { try? FileManager.default.removeItem(at: u) }
        sessions.removeAll { $0.id == id }
        scheduleSave()
    }

    /// Copies an audio file into the app and opens it as a new jam.
    /// `projectId`: the Notes project it came from (the export goes back there).
    func importFile(_ url: URL, name: String? = nil, projectId: String? = nil) async {
        guard !busy else { return }
        busy = true
        message = L("Import de \(url.lastPathComponent)…")
        let id = NotesClock.uid()
        let docs = self.docs, folder = Self.folder
        let result = await Task.detached(priority: .userInitiated) {
            Result<(String, Double, [Double]), Error> {
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                let fm = FileManager.default
                try fm.createDirectory(at: docs.appendingPathComponent(folder, isDirectory: true), withIntermediateDirectories: true)
                let ext = url.pathExtension.isEmpty ? "wav" : url.pathExtension
                let rel = "\(folder)/\(id).\(ext)"
                let dest = docs.appendingPathComponent(rel)
                try fm.copyItem(at: url, to: dest)
                do {
                    let (duration, peaks) = try NotesStore.analyze(dest, bins: 600)
                    return (rel, duration, peaks)
                } catch {
                    try? fm.removeItem(at: dest)
                    throw error
                }
            }
        }.value
        busy = false
        switch result {
        case .success(let (rel, duration, peaks)):
            message = ""
            let title = name ?? url.deletingPathExtension().lastPathComponent
            sessions.append(ChopSession(id: id, name: String(title.prefix(120)), stored: rel,
                                        duration: duration, peaks: peaks, projectId: projectId))
            scheduleSave()
            open(id)
        case .failure:
            message = L("Impossible de lire \(url.lastPathComponent). Essayez un fichier WAV, AIFF, M4A ou MP3.")
        }
    }

    func rename(_ name: String) { update { $0.name = String(name.prefix(120)) } }

    // MARK: - Settings

    func setBpm(_ v: Int) {
        let bpm = min(240, max(40, v))
        guard bpm != current?.bpm else { return }
        update(replay: true) { $0.bpm = bpm }
        if let s = current, s.offset >= s.barDur { update(replay: true) { $0.offset = $0.offset.truncatingRemainder(dividingBy: $0.barDur) } }
    }

    /// Tap tempo: the average of the last taps, reset after a 2-second pause.
    func tap() {
        let now = Date().timeIntervalSince1970
        if let last = taps.last, now - last > 2 { taps.removeAll() }
        taps.append(now)
        if taps.count > 6 { taps.removeFirst() }
        guard taps.count >= 2 else { return }
        let avg = (taps.last! - taps.first!) / Double(taps.count - 1)
        if avg > 0 { setBpm(Int((60 / avg).rounded())) }
    }

    /// First beat: moves the grid so that it falls on the 1 of the jam (always within the first bar).
    func nudgeOffset(_ d: Double) {
        guard let s = current else { return }
        var v = s.offset + d
        if v < 0 { v += s.barDur }
        if v >= s.barDur { v -= s.barDur }
        update(replay: true) { $0.offset = (v * 1000).rounded() / 1000 }
    }

    /// The 1 is where the playhead is now.
    func offsetHere() {
        guard let s = current else { return }
        let t = playing ? livePos : cutPos
        update(replay: true) { $0.offset = (t.truncatingRemainder(dividingBy: s.barDur) * 1000).rounded() / 1000 }
    }

    func setGrid(_ on: Bool) { update { $0.grid = on } }
    func setLoop(_ on: Bool) { update(replay: mode == .arrange) { $0.loop = on } }
    func setClick(_ on: Bool) {
        update { $0.click = on }
        player.setClick(on)
    }

    // MARK: - Playback

    private var livePos: Double {
        guard let st = player.state, player.rate > 0 else { return cutPos }
        return Double(st.src) / player.rate
    }

    func togglePlay() { playing ? stop() : play() }

    func play() {
        guard let s = current, let url = audioURL(s) else {
            message = L("Le fichier audio de ce jam est introuvable.")
            return
        }
        do {
            let rate = try fileRate(url)
            let f = { (t: Double) in Int64((t * rate).rounded()) }
            var segs: [ChopProducer.Segment]
            var loop = false
            var skip: Int64 = 0
            switch mode {
            case .cut:
                if let id = loopBlock, let b = s.block(id) {
                    let sp = s.span(b)
                    segs = [.init(src: f(sp.start), len: f(sp.len))]
                    loop = true
                    if cutPos > sp.start && cutPos < sp.start + sp.len { skip = f(cutPos - sp.start) } else { cutPos = sp.start }
                } else {
                    if cutPos >= s.duration - 0.05 { cutPos = 0 }
                    segs = [.init(src: f(cutPos), len: f(s.duration - cutPos))]
                }
            case .arrange:
                segs = arrangementSegments(s, rate: rate)
                guard !segs.isEmpty else { return }
                if arrPos >= arrSeconds - 0.05 { arrPos = 0 }
                skip = f(arrPos)   // start where the playhead is
                loop = s.loop
            }
            try player.play(url: url, segments: segs, loop: loop, skip: skip, click: s.click, bpm: s.bpm, offset: s.offset)
            playing = true
            startTimer()
        } catch {
            message = L("La lecture n’a pas pu démarrer.")
        }
    }

    private var rateCache: (URL, Double)?
    private func fileRate(_ url: URL) throws -> Double {
        if let c = rateCache, c.0 == url { return c.1 }
        let r = try ChopFileSource(url: url, capacity: 16).rate
        rateCache = (url, r)
        return r
    }

    func arrangementSegments(_ s: ChopSession, rate: Double) -> [ChopProducer.Segment] {
        s.arr.compactMap { s.block($0.block) }.map { b in
            let sp = s.span(b)
            return ChopProducer.Segment(src: Int64((sp.start * rate).rounded()), len: Int64((sp.len * rate).rounded()))
        }
    }

    /// Stops and keeps the playhead where the sound was. `m`: the view that was playing.
    func stop(in m: Mode? = nil) {
        guard playing else { return }
        if let st = player.state, player.rate > 0 {
            if (m ?? mode) == .cut { cutPos = Double(st.src) / player.rate } else { arrPos = arrTime(st.out) }
        }
        player.stop()
        playing = false
        timer?.invalidate(); timer = nil
    }

    private func restart() {
        stop()
        play()
    }

    private func ended() {
        player.stop()
        playing = false
        timer?.invalidate(); timer = nil
        if mode == .cut { if loopBlock == nil { cutPos = current?.duration ?? 0 } } else { arrPos = arrSeconds }
    }

    func seek(fraction f: Double) {
        guard let s = current else { return }
        let wasPlaying = playing
        stop()
        loopBlock = nil
        cutPos = max(0, min(1, f)) * s.duration
        if wasPlaying { play() }
    }

    /// Plays one block in a loop (touch again: stops the loop).
    func loop(_ id: String) {
        guard let s = current, let b = s.block(id) else { return }
        if loopBlock == id && playing { stop(); loopBlock = nil; return }
        stop()
        loopBlock = id
        cutPos = s.span(b).start
        play()
    }

    private func arrTime(_ out: Int64) -> Double {
        guard player.rate > 0 else { return arrPos }
        let total = arrSeconds
        let t = Double(out) / player.rate
        return total > 0 ? t.truncatingRemainder(dividingBy: total) : 0
    }

    private func startTimer() {
        timer?.invalidate()
        let t = Timer(timeInterval: 1.0 / 30, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func tick() {
        guard let st = player.state, player.rate > 0 else { return }
        if mode == .cut { cutPos = Double(st.src) / player.rate } else { arrPos = arrTime(st.out) }
        if st.ended { ended() }
    }

    // MARK: - Blocks

    /// Length of the arrangement as played (blocks clamped to the file)
    var arrSeconds: Double {
        guard let s = current else { return 0 }
        return s.arr.reduce(0) { $0 + (s.block($1.block).map { s.span($0).len } ?? 0) }
    }

    /// Playhead in bars (cut view)
    var cutBar: Double { current.map { $0.bar(at: cutPos) } ?? 0 }

    /// First touch: start of a passage. Second touch: its end; the passage becomes the next block.
    func mark() {
        guard let s = current else { return }
        let raw = s.bar(at: playing ? livePos : cutPos)
        let bar = s.grid ? raw.rounded() : (raw * 100).rounded() / 100
        guard let start = markStart else {
            markStart = min(max(0, bar), max(0, s.bars - 1))
            loopBlock = nil
            return
        }
        markStart = nil
        let a = min(start, bar), len = abs(bar - start)
        guard len >= (s.grid ? 1 : 0.25) else {
            message = L("Passage trop court : touchez au début, laissez jouer, puis touchez à la fin.")
            return
        }
        guard let letter = ChopPalette.letters.first(where: { l in !s.blocks.contains { $0.id == l } }) else {
            message = L("Huit blocs au plus : supprimez-en un pour en marquer un autre.")
            return
        }
        message = ""
        update { $0.blocks.append(ChopBlock(id: letter, name: L("Bloc \(letter)"), start: max(0, a), len: len)) }
    }

    func cancelMark() { markStart = nil }

    /// Trim, free (never snapped to the grid): new start and end of a block, in seconds of the file.
    func trim(_ id: String, startTime: Double, endTime: Double) {
        guard let s = current, s.block(id) != nil else { return }
        let minLen = 0.05
        let t0 = min(max(0, startTime), s.duration - minLen)
        let t1 = min(max(t0 + minLen, endTime), s.duration)
        let a = s.bar(at: t0), len = (t1 - t0) / s.barDur
        update(replay: mode == .arrange) { s in
            if let i = s.blocks.firstIndex(where: { $0.id == id }) { s.blocks[i].start = a; s.blocks[i].len = len }
        }
        if loopBlock == id && playing { loopBlock = nil; loop(id) }   // hear the new edges at once
    }

    /// Detailed peaks of a part of the jam (for the zoomed Trim waveform), normalised to that part.
    nonisolated static func peaks(_ url: URL, from t0: Double, to t1: Double, bins: Int) -> [Double] {
        guard let file = try? AVAudioFile(forReading: url), t1 > t0, bins > 0 else { return [] }
        let rate = file.processingFormat.sampleRate
        let f0 = AVAudioFramePosition(max(0, t0) * rate)
        let f1 = min(file.length, AVAudioFramePosition(t1 * rate))
        let total = f1 - f0
        guard total > 0, let buf = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(total)) else { return [] }
        file.framePosition = f0
        guard (try? file.read(into: buf, frameCount: AVAudioFrameCount(total))) != nil, let data = buf.floatChannelData else { return [] }
        let n = Int(buf.frameLength)
        var out = [Double](repeating: 0, count: bins)
        for b in 0..<bins {
            let lo = b * n / bins, hi = max(lo + 1, (b + 1) * n / bins)
            guard lo < n else { break }
            for c in 0..<Int(buf.format.channelCount) {
                var m: Float = 0
                vDSP_maxmgv(data[c] + lo, 1, &m, vDSP_Length(min(hi, n) - lo))
                out[b] = max(out[b], Double(m))
            }
        }
        let top = out.max() ?? 0
        return top > 0 ? out.map { $0 / top } : out
    }

    func renameBlock(_ id: String, _ name: String) {
        update { s in
            if let i = s.blocks.firstIndex(where: { $0.id == id }) { s.blocks[i].name = String(name.prefix(40)) }
        }
    }

    func deleteBlock(_ id: String) {
        if loopBlock == id { stop(); loopBlock = nil }
        update(replay: mode == .arrange) { s in
            s.blocks.removeAll { $0.id == id }
            s.arr.removeAll { $0.block == id }
        }
        selected = nil
    }

    // MARK: - Arrangement

    /// Adds a block after the selected slot, or at the end.
    func add(_ id: String) {
        guard let s = current else { return }
        let at = selected.map { min($0 + 1, s.arr.count) } ?? s.arr.count
        update(replay: mode == .arrange) { $0.arr.insert(ChopItem(key: NotesClock.uid(), block: id), at: at) }
        if mode == .arrange { selected = at }
        notice = ""
    }

    func move(_ d: Int) {
        guard let s = current, let i = selected else { return }
        let j = i + d
        guard j >= 0, j < s.arr.count else { return }
        update(replay: true) { $0.arr.swapAt(i, j) }
        selected = j
    }

    func duplicate() {
        guard let s = current, let i = selected, i < s.arr.count else { return }
        add(s.arr[i].block)
    }

    func removeSelected() {
        guard let i = selected else { return }
        update(replay: true) { s in if i < s.arr.count { s.arr.remove(at: i) } }
        selected = nil
    }

    /// Selects a slot (touch again: unselects). Stopped, the playhead goes to its start.
    func select(_ i: Int) {
        selected = selected == i ? nil : i
        guard let s = current, !playing, let k = selected else { return }
        arrPos = s.arr.prefix(k).reduce(0) { $0 + (s.block($1.block).map { s.span($0).len } ?? 0) }
    }

    /// Index of the slot being played
    /// How far the playhead is in a slot of the arrangement (0 to 1), nil when it is not playing.
    func slotProgress(_ k: Int) -> Double? {
        guard let s = current, playing, mode == .arrange, k < s.arr.count else { return nil }
        var t = 0.0
        for (i, it) in s.arr.enumerated() {
            let len = s.block(it.block).map { s.span($0).len } ?? 0
            if i == k {
                guard len > 0, arrPos >= t, arrPos < t + len else { return nil }
                return (arrPos - t) / len
            }
            t += len
        }
        return nil
    }

    var currentSlot: Int? {
        guard let s = current, playing, mode == .arrange else { return nil }
        var t = 0.0
        for (k, it) in s.arr.enumerated() {
            t += (s.block(it.block).map { s.span($0).len } ?? 0)
            if arrPos < t { return k }
        }
        return nil
    }

    // MARK: - Export

    /// "Jam du 12 déc. - arrangement - 98 BPM.wav", in a temporary folder.
    func renderArrangement() async -> URL? {
        guard let s = current, let url = audioURL(s), !s.arr.isEmpty else { return nil }
        stop()
        busy = true
        notice = ""
        message = L("Export de l’arrangement…")
        let base = "\(s.name) - arrangement - \(s.bpm) BPM"
        let safe = String(base.map { "/:\\?%*|\"<>".contains($0) ? "-" : $0 }.prefix(120))
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("Chop/\(NotesClock.uid())", isDirectory: true)
        let dest = dir.appendingPathComponent(safe).appendingPathExtension("wav")
        let result = await Task.detached(priority: .userInitiated) { [s] in
            Result<URL, Error> {
                try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                let rate = try ChopFileSource(url: url, capacity: 16).rate
                let segs = s.arr.compactMap { s.block($0.block) }.map { b -> ChopProducer.Segment in
                    let sp = s.span(b)
                    return ChopProducer.Segment(src: Int64((sp.start * rate).rounded()), len: Int64((sp.len * rate).rounded()))
                }
                try ChopExport.render(jam: url, segments: segs, to: dest)
                return dest
            }
        }.value
        busy = false
        switch result {
        case .success(let u):
            message = ""
            return u
        case .failure:
            message = L("L’export a échoué (espace de stockage plein ?).")
            return nil
        }
    }

    /// New version in the Notes project the jam came from, or in a new project named after the jam.
    func exportToNotes(_ notes: NotesStore) async {
        guard let s = current, let file = await renderArrangement() else { return }
        let pid: String
        if let p = s.projectId, notes.project(p) != nil {
            pid = p
        } else {
            pid = notes.newProject()
            notes.update(pid) { $0.name = s.name }
            notes.open(nil)
            update { $0.projectId = pid }
        }
        await notes.addBounce(to: pid, from: file)
        try? FileManager.default.removeItem(at: file.deletingLastPathComponent())
        let name = notes.project(pid)?.name ?? s.name
        let label = notes.project(pid)?.bounces.last?.label ?? ""
        notice = L("Exporté : \(label) de « \(name) » dans Notes.")
    }

    func exportToComparo(_ comparo: ComparoModel) async {
        guard let file = await renderArrangement() else { return }
        comparo.load(.B, file)
        notice = L("Exporté et mis en B dans Comparo.")
    }
}
