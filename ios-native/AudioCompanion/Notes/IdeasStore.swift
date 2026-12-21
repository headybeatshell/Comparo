import Foundation

/// The ideas of Rec: "Notes - idées.json" plus the recordings in "Idées/", in the app's
/// Documents folder (visible in Fichiers › Sur mon iPhone › Studio Buddy).
@MainActor
final class IdeasStore: ObservableObject {
    @Published private(set) var ideas: [Idea] = []
    @Published var openId: String?
    @Published var message = ""
    @Published private(set) var busy = false

    static let folder = "Idées"
    let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    private var dataURL: URL { docs.appendingPathComponent("Notes - idées.json") }
    private var saveWork: DispatchWorkItem?
    private let io = DispatchQueue(label: "ideas.save", qos: .utility)

    init() { load() }

    // MARK: - Persistence

    private func load() {
        guard let data = try? Data(contentsOf: dataURL) else { return }
        if let list = try? JSONDecoder().decode([Idea].self, from: data) { ideas = list }
        else { message = L("Le fichier des idées de Rec n’a pas pu être lu.") }
    }

    private func scheduleSave() {
        saveWork?.cancel()
        let snapshot = ideas, url = dataURL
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
        if let data = try? enc.encode(ideas) { try? data.write(to: dataURL, options: .atomic) }
    }

    // MARK: - Access

    func idea(_ id: String?) -> Idea? { ideas.first { $0.id == id } }

    func audioURL(_ i: Idea) -> URL? {
        let u = docs.appendingPathComponent(i.stored)
        return FileManager.default.fileExists(atPath: u.path) ? u : nil
    }

    func update(_ id: String, _ change: (inout Idea) -> Void) {
        guard let i = ideas.firstIndex(where: { $0.id == id }) else { return }
        change(&ideas[i])
        ideas[i].updatedAt = NotesClock.now
        scheduleSave()
    }

    // MARK: - New ideas

    /// Where the recorder writes a new take.
    func newRecordingURL(_ id: String) -> URL? {
        let dir = docs.appendingPathComponent(Self.folder, isDirectory: true)
        guard (try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)) != nil else { return nil }
        return dir.appendingPathComponent("\(id).wav")
    }

    /// A finished take from the recorder becomes the newest idea, opened.
    func add(_ take: RecordedTake) async {
        let rel = "\(Self.folder)/\(take.url.lastPathComponent)"
        let url = take.url
        let normalize = take.normalize
        let peaks = await Task.detached(priority: .userInitiated) {
            if normalize { TakeNormalizer.run(url) }
            return (try? NotesStore.analyze(url))?.1 ?? []
        }.value
        let now = NotesClock.now
        let idea = Idea(id: take.id, name: NotesClock.ideaName(now), stored: rel,
                        duration: (take.duration * 100).rounded() / 100, peaks: peaks, bpm: take.bpm, createdAt: now)
        ideas.append(idea)
        scheduleSave()
    }

    /// An audio file from elsewhere (Dictaphone, Fichiers, AirDrop…) becomes an idea.
    func importFile(_ url: URL) async {
        busy = true
        message = L("Import de \(url.lastPathComponent)…")
        let id = NotesClock.uid()
        let docs = self.docs, folder = Self.folder
        let result = await Task.detached(priority: .userInitiated) {
            Result<(String, Double, [Double]), Error> {
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                let fm = FileManager.default
                let dir = docs.appendingPathComponent(folder, isDirectory: true)
                try fm.createDirectory(at: dir, withIntermediateDirectories: true)
                let ext = url.pathExtension.isEmpty ? "m4a" : url.pathExtension
                let rel = "\(folder)/\(id).\(ext)"
                try fm.copyItem(at: url, to: docs.appendingPathComponent(rel))
                let (duration, peaks) = try NotesStore.analyze(docs.appendingPathComponent(rel))
                return (rel, duration, peaks)
            }
        }.value
        busy = false
        switch result {
        case .success(let (rel, duration, peaks)):
            message = ""
            let name = url.deletingPathExtension().lastPathComponent
            ideas.append(Idea(id: id, name: name, stored: rel, duration: (duration * 100).rounded() / 100,
                              peaks: peaks, createdAt: NotesClock.now))
            scheduleSave()
        case .failure:
            message = L("Impossible de lire \(url.lastPathComponent). Essayez un fichier WAV, AIFF, M4A ou MP3.")
        }
    }

    // MARK: - Removing, sharing, promoting

    func delete(_ id: String) {
        guard let i = idea(id) else { return }
        if let u = audioURL(i) { try? FileManager.default.removeItem(at: u) }
        ideas.removeAll { $0.id == id }
        if openId == id { openId = nil }
        scheduleSave()
    }

    /// A copy with a readable name ("Idée du 18 déc. à 13 h 20 - 92 BPM.wav"), to send to a Mac or a DAW.
    func shareURL(_ i: Idea) -> URL? {
        guard let src = audioURL(i) else { return nil }
        var base = i.displayName
        if let bpm = i.bpm { base += " - \(bpm) BPM" }
        let safe = base.map { "/:\\?%*|\"<>".contains($0) ? "-" : $0 }
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("Partage/\(i.id)", isDirectory: true)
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

    /// Turns an idea into a Notes project at the "Idée" stage: the recording becomes V1,
    /// and the tag, tempo, key and text go into the project's notes. The idea leaves the notebook.
    @discardableResult
    /// Moves the recording into the Bounces folder; returns its stored path and file name.
    private func moveToBounces(_ i: Idea) -> (rel: String, fileName: String, bounceId: String)? {
        guard let src = audioURL(i) else {
            message = L("Le fichier audio de cette idée est introuvable.")
            return nil
        }
        let fm = FileManager.default
        let bounceId = NotesClock.uid()
        let fileName = "\(i.displayName).\(src.pathExtension)".replacingOccurrences(of: "/", with: "-")
        let rel = "Bounces/\(bounceId) - \(fileName)"
        do {
            try fm.createDirectory(at: docs.appendingPathComponent("Bounces", isDirectory: true), withIntermediateDirectories: true)
            try fm.moveItem(at: src, to: docs.appendingPathComponent(rel))
        } catch {
            message = L("Impossible de déplacer l’enregistrement vers le projet.")
            return nil
        }
        return (rel, fileName, bounceId)
    }

    private func forget(_ id: String) {
        ideas.removeAll { $0.id == id }
        if openId == id { openId = nil }
        scheduleSave()
    }

    /// Adds the idea as the next version of an existing project, then opens that project.
    func addToProject(_ id: String, project pid: String, in notes: NotesStore) -> Bool {
        guard let i = idea(id), let p = notes.project(pid), let m = moveToBounces(i) else { return false }
        var facts: [String] = []
        if !i.tag.isEmpty { facts.append(IdeaTags.label(i.tag)) }
        if let bpm = i.bpm { facts.append("\(bpm) BPM") }
        if !i.key.trimmingCharacters(in: .whitespaces).isEmpty { facts.append(i.key) }
        if !i.text.isEmpty { facts.append(i.text) }
        let bounce = Bounce(id: m.bounceId, label: p.nextLabel, file: m.fileName, duration: i.duration, peaks: i.peaks,
                            createdAt: i.createdAt,
                            comment: facts.isEmpty ? L("Idée enregistrée") : facts.joined(separator: " · "),
                            stored: m.rel)
        notes.update(pid) { $0.bounces.append(bounce) }
        notes.open(pid)
        forget(id)
        return true
    }

    func makeProject(_ id: String, in notes: NotesStore) -> String? {
        guard let i = idea(id), let m = moveToBounces(i) else { return nil }
        let (rel, fileName, bounceId) = (m.rel, m.fileName, m.bounceId)
        var lines: [String] = []
        var facts: [String] = []
        if !i.tag.isEmpty { facts.append(IdeaTags.label(i.tag)) }
        if let bpm = i.bpm { facts.append("\(bpm) BPM") }
        if !i.key.trimmingCharacters(in: .whitespaces).isEmpty { facts.append(i.key) }
        if !facts.isEmpty { lines.append(facts.joined(separator: " · ")) }
        if !i.text.isEmpty { lines.append(i.text) }

        let bounce = Bounce(id: bounceId, label: "V1", file: fileName, duration: i.duration, peaks: i.peaks,
                            createdAt: i.createdAt, comment: L("Idée enregistrée"), stored: rel)
        let pid = notes.newProject(name: i.displayName, notes: lines.joined(separator: "\n"), bounce: bounce)
        forget(id)
        return pid
    }
}
