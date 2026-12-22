import Accelerate
import AVFoundation
import Foundation

/// Projects live in one JSON file in the app's Documents folder, and each bounce's audio is copied
/// next to it, in "Bounces/". Both are visible in Fichiers › Sur mon iPhone › Studio Buddy.
/// (Same file names as the earlier hybrid app, so its projects are picked up.)
@MainActor
final class NotesStore: ObservableObject {
    @Published private(set) var projects: [Project] = []
    @Published var openId: String?
    @Published var bounceId: String?
    @Published var message = ""
    @Published private(set) var busy = false

    let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    private var dataURL: URL { docs.appendingPathComponent("Notes - projets.json") }
    private var saveWork: DispatchWorkItem?
    private let io = DispatchQueue(label: "notes.save", qos: .utility)

    init() { load() }

    // MARK: - Persistence

    private func load() {
        guard let data = try? Data(contentsOf: dataURL) else { return }
        if let list = try? JSONDecoder().decode([Project].self, from: data) { projects = list }
        else if let b = try? JSONDecoder().decode(NotesBackup.self, from: data) { projects = b.projects }
        else { message = L("Le fichier des projets n’a pas pu être lu.") }
    }

    private func scheduleSave() {
        saveWork?.cancel()
        let snapshot = projects, url = dataURL
        let work = DispatchWorkItem {
            let enc = JSONEncoder()
            enc.outputFormatting = [.prettyPrinted, .sortedKeys]
            guard let data = try? enc.encode(snapshot) else { return }
            try? data.write(to: url, options: .atomic)
        }
        saveWork = work
        io.asyncAfter(deadline: .now() + 0.4, execute: work)
    }

    /// Writes now (when the app goes to the background).
    func flush() {
        guard let work = saveWork else { return }
        saveWork = nil
        work.cancel()
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? enc.encode(projects) { try? data.write(to: dataURL, options: .atomic) }
    }

    // MARK: - Access

    func project(_ id: String?) -> Project? { projects.first { $0.id == id } }
    var current: Project? { project(openId) }
    var currentBounce: Bounce? { current?.bounces.first { $0.id == bounceId } }

    func update(_ id: String, touch: Bool = true, _ change: (inout Project) -> Void) {
        guard let i = projects.firstIndex(where: { $0.id == id }) else { return }
        change(&projects[i])
        if touch { projects[i].updatedAt = NotesClock.now }
        scheduleSave()
    }

    func updateBounce(_ pid: String, _ bid: String, touch: Bool = true, _ change: (inout Bounce) -> Void) {
        update(pid, touch: touch) { p in
            guard let j = p.bounces.firstIndex(where: { $0.id == bid }) else { return }
            change(&p.bounces[j])
        }
    }

    func audioURL(_ b: Bounce) -> URL? {
        guard let s = b.stored else { return nil }
        let u = docs.appendingPathComponent(s)
        return FileManager.default.fileExists(atPath: u.path) ? u : nil
    }

    /// "Audio + notes": the version's file with each timed note as a WAV marker
    /// (the copy only, the stored file is untouched), plus the notes as a text file.
    func shareWithNotes(_ p: Project, _ b: Bounce) -> [URL] {
        guard let audio = shareURL(p, b) else { return [] }
        let notes = b.notes.sorted { $0.t < $1.t }
        if audio.pathExtension.lowercased() == "wav" {
            try? WavMarkers.write(notes.map { .init(seconds: $0.t, label: $0.text) }, to: audio)
        }
        var lines = ["\(p.name) — \(b.label)"]
        if !b.comment.isEmpty { lines.append(b.comment) }
        lines.append(L("Exporté depuis Studio Buddy le \(NotesClock.day(NotesClock.now))"))
        lines.append("")
        lines += notes.map { "\(Format.time($0.t))  \($0.text)" }
        let txt = audio.deletingPathExtension().appendingPathExtension("txt")
        let name = txt.deletingPathExtension().lastPathComponent + " - " + L("notes")
        let dest = txt.deletingLastPathComponent().appendingPathComponent(name).appendingPathExtension("txt")
        guard (try? (lines.joined(separator: "\n") + "\n").write(to: dest, atomically: true, encoding: .utf8)) != nil else {
            return [audio]
        }
        return [audio, dest]
    }

    /// A copy of the version's file with a readable name ("Project - V2.wav"), for the share sheet.
    func shareURL(_ p: Project, _ b: Bounce) -> URL? {
        guard let src = audioURL(b) else { return nil }
        let base = "\(p.name) - \(b.label)"
        let safe = base.map { "/:\\?%*|\"<>".contains($0) ? "-" : $0 }
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("Partage/\(b.id)", isDirectory: true)
        let dest = dir.appendingPathComponent(String(safe.prefix(120))).appendingPathExtension(src.pathExtension)
        do {
            try? FileManager.default.removeItem(at: dir)
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            try FileManager.default.copyItem(at: src, to: dest)
            return dest
        } catch {
            return src
        }
    }

    // MARK: - Projects

    func open(_ id: String?) {
        openId = id
        bounceId = nil
    }

    @discardableResult
    func newProject() -> String {
        let now = NotesClock.now
        let p = Project(id: NotesClock.uid(), name: L("Nouveau projet"), status: NotesClock.statuses[0], createdAt: now, updatedAt: now)
        projects.append(p)
        scheduleSave()
        open(p.id)
        return p.id
    }

    /// A project made from an idea of the notebook: its recording (already in "Bounces/") becomes V1.
    @discardableResult
    func newProject(name: String, notes: String, bounce: Bounce) -> String {
        let now = NotesClock.now
        let p = Project(id: NotesClock.uid(), name: String(name.prefix(120)), status: NotesClock.statuses[0],
                        notes: notes, bounces: [bounce], createdAt: now, updatedAt: now)
        projects.append(p)
        scheduleSave()
        open(p.id)
        return p.id
    }

    func deleteProject(_ id: String) {
        guard let p = project(id) else { return }
        for b in p.bounces { removeAudio(b) }
        projects.removeAll { $0.id == id }
        if openId == id { openId = nil; bounceId = nil }
        scheduleSave()
    }

    // MARK: - Bounces

    /// Copies the file into the app, draws its waveform and adds it as the next version.
    func addBounce(to pid: String, from url: URL) async {
        guard project(pid) != nil else { return }
        busy = true
        message = L("Analyse de \(url.lastPathComponent)…")
        let id = NotesClock.uid()
        let docs = self.docs
        let result = await Task.detached(priority: .userInitiated) {
            Result<(String, Double, [Double]), Error> {
                let rel = try NotesStore.copyIn(url, id: id, docs: docs)
                let (duration, peaks) = try NotesStore.analyze(docs.appendingPathComponent(rel))
                return (rel, duration, peaks)
            }
        }.value
        busy = false
        switch result {
        case .success(let (rel, duration, peaks)):
            message = ""
            update(pid) { p in
                p.bounces.append(Bounce(id: id, label: p.nextLabel, file: url.lastPathComponent,
                                        duration: (duration * 100).rounded() / 100, peaks: peaks,
                                        createdAt: NotesClock.now, stored: rel))
            }
        case .failure:
            message = L("Impossible de lire \(url.lastPathComponent). Essayez un fichier WAV, AIFF, FLAC ou MP3.")
        }
    }

    /// For a version whose audio is missing (e.g. imported from the website): link a file again.
    func attachAudio(_ pid: String, _ bid: String, from url: URL) async {
        let docs = self.docs
        let result = await Task.detached(priority: .userInitiated) {
            Result<(String, Double, [Double]), Error> {
                let rel = try NotesStore.copyIn(url, id: bid, docs: docs)
                let (duration, peaks) = try NotesStore.analyze(docs.appendingPathComponent(rel))
                return (rel, duration, peaks)
            }
        }.value
        guard case .success(let (rel, duration, peaks)) = result else {
            message = L("Impossible de lire \(url.lastPathComponent).")
            return
        }
        updateBounce(pid, bid, touch: false) { b in
            if let old = b.stored, old != rel { try? FileManager.default.removeItem(at: docs.appendingPathComponent(old)) }
            b.stored = rel
            if b.peaks.isEmpty || b.duration == 0 { b.peaks = peaks; b.duration = (duration * 100).rounded() / 100 }
        }
    }

    func deleteBounce(_ pid: String, _ bid: String) {
        guard let b = project(pid)?.bounces.first(where: { $0.id == bid }) else { return }
        removeAudio(b)
        update(pid) { $0.bounces.removeAll { $0.id == bid } }
        if bounceId == bid { bounceId = nil }
    }

    private func removeAudio(_ b: Bounce) {
        if let u = audioURL(b) { try? FileManager.default.removeItem(at: u) }
    }

    // MARK: - Notes on the timeline

    func addNote(_ pid: String, _ bid: String, at t: Double, text: String) {
        let n = NoteItem(id: NotesClock.uid(), t: (t * 100).rounded() / 100, text: text, createdAt: NotesClock.now)
        updateBounce(pid, bid) { $0.notes.append(n) }
    }

    func deleteNote(_ pid: String, _ bid: String, _ nid: String) {
        updateBounce(pid, bid) { $0.notes.removeAll { $0.id == nid } }
    }

    // MARK: - Backup from the website

    // MARK: - File work (off the main thread)

    nonisolated static func copyIn(_ url: URL, id: String, docs: URL) throws -> String {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let fm = FileManager.default
        let dir = docs.appendingPathComponent("Bounces", isDirectory: true)
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        let safe = url.lastPathComponent.replacingOccurrences(of: "/", with: "_")
        let rel = "Bounces/\(id) - \(safe)"
        let dest = docs.appendingPathComponent(rel)
        if fm.fileExists(atPath: dest.path) { try fm.removeItem(at: dest) }
        try fm.copyItem(at: url, to: dest)
        return rel
    }

    /// Duration and 240 peak values (0…1) for the waveform, reading the file in chunks.
    nonisolated static func analyze(_ url: URL, bins: Int = 240) throws -> (Double, [Double]) {
        let file = try AVAudioFile(forReading: url)
        let total = file.length
        guard total > 0 else { throw AudioLoadError.empty }
        let format = file.processingFormat
        let chunk: AVAudioFrameCount = 1 << 16
        guard let buf = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: chunk) else { throw AudioLoadError.unreadable }
        var peaks = [Double](repeating: 0, count: bins)
        var frame: AVAudioFramePosition = 0
        while frame < total {
            try file.read(into: buf, frameCount: min(chunk, AVAudioFrameCount(total - frame)))
            let n = Int(buf.frameLength)
            if n == 0 { break }
            guard let data = buf.floatChannelData else { break }
            // Each bin covers frames [b * total / bins, (b + 1) * total / bins)
            let end = frame + AVAudioFramePosition(n)
            var b = Int(frame * AVAudioFramePosition(bins) / total)
            while b < bins {
                let b0 = AVAudioFramePosition(b) * total / AVAudioFramePosition(bins)
                let b1 = AVAudioFramePosition(b + 1) * total / AVAudioFramePosition(bins)
                let lo = max(b0, frame), hi = min(b1, end)
                if lo >= end { break }
                if hi > lo {
                    for c in 0..<Int(format.channelCount) {
                        var m: Float = 0
                        vDSP_maxmgv(data[c] + Int(lo - frame), 1, &m, vDSP_Length(hi - lo))
                        peaks[b] = max(peaks[b], Double(m))
                    }
                }
                if b1 > end { break }
                b += 1
            }
            frame += AVAudioFramePosition(n)
        }
        let top = peaks.max() ?? 0
        let norm = peaks.map { top > 0 ? (($0 / top) * 1000).rounded() / 1000 : 0 }
        return (Double(total) / format.sampleRate, norm)
    }
}
