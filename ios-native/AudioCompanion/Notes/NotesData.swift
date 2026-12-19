import Foundation

/// Same shape as the web version's projects (and its backups), so a backup from the site can be imported.
/// Dates are milliseconds since 1970, like JavaScript's Date.now().
struct NoteItem: Codable, Identifiable, Equatable {
    var id: String
    var t: Double
    var text: String
    var createdAt: Double
}

struct Bounce: Codable, Identifiable, Equatable {
    var id: String
    var label: String
    var file: String
    var duration: Double
    var peaks: [Double]
    var createdAt: Double
    var comment: String
    var notes: [NoteItem]
    /// Path of the audio copy, relative to the app's Documents folder
    var stored: String?

    init(id: String, label: String, file: String, duration: Double, peaks: [Double], createdAt: Double,
         comment: String = "", notes: [NoteItem] = [], stored: String? = nil) {
        self.id = id; self.label = label; self.file = file; self.duration = duration; self.peaks = peaks
        self.createdAt = createdAt; self.comment = comment; self.notes = notes; self.stored = stored
    }

    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        label = (try? c.decode(String.self, forKey: .label)) ?? "V1"
        file = (try? c.decode(String.self, forKey: .file)) ?? ""
        duration = (try? c.decode(Double.self, forKey: .duration)) ?? 0
        peaks = (try? c.decode([Double].self, forKey: .peaks)) ?? []
        createdAt = (try? c.decode(Double.self, forKey: .createdAt)) ?? NotesClock.now
        comment = (try? c.decode(String.self, forKey: .comment)) ?? ""
        notes = (try? c.decode([NoteItem].self, forKey: .notes)) ?? []
        stored = try? c.decode(String.self, forKey: .stored)
    }
}

struct Project: Codable, Identifiable, Equatable {
    var id: String
    var name: String
    var status: String
    var notes: String
    var bounces: [Bounce]
    var createdAt: Double
    var updatedAt: Double
    /// Favourite (heart). Missing in older projects and in the site's backups: false.
    var fav: Bool

    init(id: String, name: String, status: String, notes: String = "", bounces: [Bounce] = [], createdAt: Double, updatedAt: Double, fav: Bool = false) {
        self.id = id; self.name = name; self.status = status; self.notes = notes; self.bounces = bounces
        self.createdAt = createdAt; self.updatedAt = updatedAt; self.fav = fav
    }

    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        name = (try? c.decode(String.self, forKey: .name)) ?? L("Sans titre")
        let s = (try? c.decode(String.self, forKey: .status)) ?? ""
        status = NotesClock.statuses.contains(s) ? s : NotesClock.statuses[0]
        notes = (try? c.decode(String.self, forKey: .notes)) ?? ""
        bounces = try c.decode([Bounce].self, forKey: .bounces)
        createdAt = (try? c.decode(Double.self, forKey: .createdAt)) ?? NotesClock.now
        updatedAt = (try? c.decode(Double.self, forKey: .updatedAt)) ?? NotesClock.now
        fav = (try? c.decode(Bool.self, forKey: .fav)) ?? false
    }

    var isDone: Bool { status == NotesClock.done }
    var isStale: Bool { !isDone && NotesClock.now - updatedAt > Double(NotesClock.staleDays) * 86_400_000 }
    var noteCount: Int { bounces.reduce(0) { $0 + $1.notes.count } }

    /// "V3", one more than the highest version number
    var nextLabel: String {
        let n = bounces.map { Int($0.label.dropFirst()) ?? 0 }.max() ?? 0
        return "V\(n + 1)"
    }
}

/// A backup file written by the website: { app, version, exportedAt, projects }
struct NotesBackup: Codable {
    var app: String?
    var version: Int?
    var exportedAt: String?
    var projects: [Project]
}

enum NotesClock {
    static let statuses = ["Idée", "Composition", "Arrangement", "Mix", "Master", "Terminé"]
    static let done = "Terminé"
    static let staleDays = 14
    static var now: Double { Date().timeIntervalSince1970 * 1000 }

    static func uid() -> String {
        String(Int(now), radix: 36) + String(UInt32.random(in: 0...UInt32.max), radix: 36).prefix(6)
    }

    /// "à l’instant", "il y a 5 min", "il y a 3 h", "il y a 12 j"
    static func ago(_ ms: Double) -> String {
        let s = (now - ms) / 1000
        if s < 60 { return L("à l’instant") }
        if s < 3600 { return L("il y a \(Int(s / 60)) min") }
        if s < 86400 { return L("il y a \(Int(s / 3600)) h") }
        return L("il y a \(Int(s / 86400)) j")
    }

    /// "12 déc. 2026" / "Dec 12, 2026"
    static func day(_ ms: Double) -> String {
        let f = DateFormatter()
        f.locale = Lang.locale
        f.setLocalizedDateFormatFromTemplate("d MMM y")
        return f.string(from: Date(timeIntervalSince1970: ms / 1000))
    }

    /// The stages are stored in French (same data as the website); this is what the user reads.
    static func statusLabel(_ s: String) -> String {
        switch s {
        case "Idée": return L("Idée")
        case "Composition": return L("Composition")
        case "Arrangement": return L("Arrangement")
        case "Mix": return L("Mix")
        case "Master": return L("Master")
        case "Terminé": return L("Terminé")
        default: return s
        }
    }
}
