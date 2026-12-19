import SwiftUI

/// A passage of the jam, in bars from the grid's first beat (fractions when "Caler sur les mesures" is off).
struct ChopBlock: Codable, Identifiable, Equatable {
    /// Its letter, A to H
    var id: String
    var name: String
    var start: Double
    var len: Double
}

/// One slot of the arrangement (the same block can come back several times).
struct ChopItem: Codable, Identifiable, Equatable {
    var key: String
    var block: String
    var id: String { key }
}

/// A jam and everything done with it. Kept in "Chop - jams.json"; the audio is a copy in "Chop/".
/// The original file is never modified: blocks and arrangement only point into it.
struct ChopSession: Codable, Identifiable, Equatable {
    var id: String
    var name: String
    /// Path of the audio copy, relative to the app's Documents folder
    var stored: String
    var duration: Double
    var peaks: [Double]
    var bpm: Int
    /// Time of the first beat, in seconds
    var offset: Double
    var grid: Bool
    var click: Bool
    var loop: Bool
    var blocks: [ChopBlock]
    var arr: [ChopItem]
    /// Notes project the jam came from: exports go back into it as a new version
    var projectId: String?
    var createdAt: Double
    var updatedAt: Double

    init(id: String, name: String, stored: String, duration: Double, peaks: [Double], projectId: String?) {
        self.id = id; self.name = name; self.stored = stored; self.duration = duration; self.peaks = peaks
        bpm = 100; offset = 0; grid = true; click = false; loop = true; blocks = []; arr = []
        self.projectId = projectId
        createdAt = NotesClock.now; updatedAt = createdAt
    }

    /// Tolerant: a field added later never makes an older file unreadable.
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        stored = try c.decode(String.self, forKey: .stored)
        name = (try? c.decode(String.self, forKey: .name)) ?? "Jam"
        duration = (try? c.decode(Double.self, forKey: .duration)) ?? 0
        peaks = (try? c.decode([Double].self, forKey: .peaks)) ?? []
        bpm = (try? c.decode(Int.self, forKey: .bpm)) ?? 100
        offset = (try? c.decode(Double.self, forKey: .offset)) ?? 0
        grid = (try? c.decode(Bool.self, forKey: .grid)) ?? true
        click = (try? c.decode(Bool.self, forKey: .click)) ?? false
        loop = (try? c.decode(Bool.self, forKey: .loop)) ?? true
        blocks = (try? c.decode([ChopBlock].self, forKey: .blocks)) ?? []
        arr = (try? c.decode([ChopItem].self, forKey: .arr)) ?? []
        projectId = try? c.decode(String.self, forKey: .projectId)
        createdAt = (try? c.decode(Double.self, forKey: .createdAt)) ?? NotesClock.now
        updatedAt = (try? c.decode(Double.self, forKey: .updatedAt)) ?? createdAt
    }

    // MARK: - Time and bars

    var barDur: Double { 240 / Double(max(bpm, 1)) }
    /// Bars from the first beat to the end of the file
    var bars: Double { max(0, (duration - offset) / barDur) }
    var barCount: Int { max(1, Int(bars.rounded(.up))) }
    func time(ofBar b: Double) -> Double { offset + b * barDur }
    func bar(at t: Double) -> Double { (t - offset) / barDur }

    func block(_ id: String) -> ChopBlock? { blocks.first { $0.id == id } }
    /// Length of the arrangement, in bars
    var arrBars: Double { arr.reduce(0) { $0 + (block($1.block)?.len ?? 0) } }

    /// The passages to play, in seconds of the file, clamped to it.
    func span(_ b: ChopBlock) -> (start: Double, len: Double) {
        let s = min(max(0, time(ofBar: b.start)), duration)
        let e = min(max(s, time(ofBar: b.start + b.len)), duration)
        return (s, e - s)
    }
}

enum ChopPalette {
    static let letters = ["A", "B", "C", "D", "E", "F", "G", "H"]
    static let hex: [UInt32] = [0xa9ecd5, 0xf08c78, 0x9cc7f0, 0xffcf5c, 0xc9b6f2, 0xefebe6, 0xb7e48c, 0xf2a7cf]
    static func color(_ letter: String) -> Color {
        Color(hex: hex[letters.firstIndex(of: letter) ?? 0])
    }
}

extension Format {
    /// "12 mesures", "1 mesure", "2,5 mesures" ("12 bars", "1 bar", "2.5 bars")
    static func bars(_ b: Double) -> String {
        if abs(b - b.rounded()) < 0.005 { return L("\(Int(b.rounded())) mesures") }
        let text = Lang.decimal(b, 1)
        return b >= 2 ? L("\(text) mesures") : L("\(text) mesure")
    }
}
