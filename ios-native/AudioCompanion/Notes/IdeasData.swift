import Foundation

/// An idea recorded on the fly in Rec: a melody, a riff, a chord progression…
/// Ideas are kept apart from the projects, in "Notes - idées.json", so the projects file
/// stays exactly as the website writes it. Their audio lives in "Idées/".
struct Idea: Codable, Identifiable, Equatable {
    var id: String
    var name: String
    var tag: String
    var text: String
    /// Path of the audio, relative to the app's Documents folder
    var stored: String
    var duration: Double
    var peaks: [Double]
    /// Tempo of the click when it was recorded, or typed in later
    var bpm: Int?
    var key: String
    /// Shown with the heart filter
    var fav: Bool
    var createdAt: Double
    var updatedAt: Double

    init(id: String, name: String, tag: String = "", text: String = "", stored: String, duration: Double,
         peaks: [Double], bpm: Int? = nil, key: String = "", fav: Bool = false, createdAt: Double) {
        self.id = id; self.name = name; self.tag = tag; self.text = text; self.stored = stored
        self.duration = duration; self.peaks = peaks; self.bpm = bpm; self.key = key; self.fav = fav
        self.createdAt = createdAt; self.updatedAt = createdAt
    }

    /// Tolerant: a field added in a later version never makes an older file unreadable.
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        stored = try c.decode(String.self, forKey: .stored)
        name = (try? c.decode(String.self, forKey: .name)) ?? L("Idée")
        tag = (try? c.decode(String.self, forKey: .tag)) ?? ""
        text = (try? c.decode(String.self, forKey: .text)) ?? ""
        duration = (try? c.decode(Double.self, forKey: .duration)) ?? 0
        peaks = (try? c.decode([Double].self, forKey: .peaks)) ?? []
        bpm = try? c.decode(Int.self, forKey: .bpm)
        key = (try? c.decode(String.self, forKey: .key)) ?? ""
        fav = (try? c.decode(Bool.self, forKey: .fav)) ?? false
        createdAt = (try? c.decode(Double.self, forKey: .createdAt)) ?? NotesClock.now
        updatedAt = (try? c.decode(Double.self, forKey: .updatedAt)) ?? createdAt
    }

    var displayName: String { name.trimmingCharacters(in: .whitespaces).isEmpty ? L("Idée sans nom") : name }

    /// "Riff · 0:42 · 92 BPM · La mineur"
    var summary: String {
        var parts: [String] = []
        if !tag.isEmpty { parts.append(IdeaTags.label(tag)) }
        parts.append(Format.time(duration))
        if let bpm { parts.append("\(bpm) BPM") }
        if !key.trimmingCharacters(in: .whitespaces).isEmpty { parts.append(key) }
        return parts.joined(separator: " · ")
    }
}

/// What the recorder hands over when a take is finished.
struct RecordedTake: Equatable {
    let id: String
    let url: URL
    let duration: Double
    let bpm: Int?
    /// Raise the take's level once recorded (peak normalisation, pure gain).
    var normalize = false
}

enum IdeaTags {
    /// Stored in French in the ideas file; `label` is what the user reads.
    static let all = ["Mélodie", "Riff", "Accords", "Rythme", "Voix", "Autre"]

    static func label(_ t: String) -> String {
        switch t {
        case "Mélodie": return L("Mélodie")
        case "Riff": return L("Riff")
        case "Accords": return L("Accords")
        case "Rythme": return L("Rythme")
        case "Voix": return L("Voix")
        case "Autre": return L("Autre")
        default: return t
        }
    }
}

extension NotesClock {
    /// "Idée du 18 déc. à 13 h 20" / "Idea Dec 18 at 1.20 PM" (no colon, so the name also works as a file name)
    static func ideaName(_ ms: Double) -> String {
        let date = Date(timeIntervalSince1970: ms / 1000)
        let f = DateFormatter()
        f.locale = Lang.locale
        f.setLocalizedDateFormatFromTemplate("d MMM")
        let day = f.string(from: date)
        let cal = Calendar.current
        let h = cal.component(.hour, from: date), m = cal.component(.minute, from: date)
        let mm = m < 10 ? "0\(m)" : "\(m)"
        let time = Lang.isFrench ? "\(h) h \(mm)" : "\(h % 12 == 0 ? 12 : h % 12).\(mm) \(h < 12 ? "AM" : "PM")"
        return L("Idée du \(day) à \(time)")
    }
}
