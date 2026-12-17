import Foundation

/// "Écouter sur": translation simulator presets (same voicing as the web version).
enum SimMode: String, CaseIterable, Identifiable {
    case off, phone, earbuds, car, bt
    var id: String { rawValue }

    var label: String {
        switch self {
        case .off: return "Studio (original)"
        case .phone: return "Haut-parleur de téléphone"
        case .earbuds: return "Écouteurs bas de gamme"
        case .car: return "Voiture"
        case .bt: return "Enceinte Bluetooth"
        }
    }

    var preset: SimPreset? {
        switch self {
        case .off: return nil
        case .phone: return SimPreset(
            note: "Mono, presque plus de basses sous 500 Hz, médiums durs, aigus coupés, petite pièce.",
            trimDb: -3, mono: true, compressor: true,
            filters: [.init(.highPass, 480), .init(.highPass, 480), .init(.peak, 1000, q: 1.0, gain: -2),
                      .init(.peak, 2600, q: 1.2, gain: 6), .init(.lowPass, 9000)],
            room: .init(size: .small, wet: 12))
        case .earbuds: return SimPreset(
            note: "Stéréo, basses maigres, pic agressif vers 4–5 kHz, extrême aigu atténué.",
            trimDb: -5, mono: false, compressor: false,
            filters: [.init(.highPass, 90), .init(.lowShelf, 220, gain: -4), .init(.peak, 4500, q: 2.0, gain: 6),
                      .init(.lowPass, 13000)],
            room: nil)
        case .car: return SimPreset(
            note: "Basses gonflées par l’habitacle, bas-médiums qui traînent, aigus ternes, réflexions très courtes.",
            trimDb: -7, mono: false, compressor: false,
            filters: [.init(.highPass, 35), .init(.lowShelf, 120, gain: 6), .init(.peak, 320, q: 1.4, gain: 3),
                      .init(.peak, 3000, q: 1.0, gain: -3), .init(.lowPass, 11000)],
            room: .init(size: .small, wet: 14))
        case .bt: return SimPreset(
            note: "Mono, bosse de basse vers 130 Hz puis rien en dessous, limiteur intégré, pièce de taille moyenne.",
            trimDb: -5, mono: true, compressor: true,
            filters: [.init(.highPass, 75), .init(.peak, 130, q: 1.5, gain: 5), .init(.peak, 2500, q: 1.0, gain: -2),
                      .init(.lowPass, 15000)],
            room: .init(size: .medium, wet: 18))
        }
    }
}

struct SimPreset {
    struct Filter {
        enum Kind { case highPass, lowPass, peak, lowShelf }
        var kind: Kind, frequency: Double, q: Double, gain: Double
        init(_ kind: Kind, _ frequency: Double, q: Double = 0.7, gain: Double = 0) {
            self.kind = kind; self.frequency = frequency; self.q = q; self.gain = gain
        }
        /// Bandwidth in octaves for a given Q (peaking filters).
        var bandwidthOctaves: Double { 2 * asinh(1 / (2 * q)) / log(2) }
    }
    struct Room { enum Size { case small, medium }; var size: Size; var wet: Double }
    var note: String, trimDb: Double, mono: Bool, compressor: Bool, filters: [Filter], room: Room?
}

/// Streaming normalization preview.
enum NormMode: String, CaseIterable, Identifiable {
    case off, spotify, apple, youtube
    var id: String { rawValue }

    var label: String {
        switch self {
        case .off: return "Aucune"
        case .spotify: return "Spotify"
        case .apple: return "Apple Music"
        case .youtube: return "YouTube"
        }
    }
    var chip: String {
        switch self {
        case .off: return "Origine"
        case .spotify, .youtube: return "−14 LUFS"
        case .apple: return "−16 LUFS"
        }
    }
    var target: Double? {
        switch self { case .off: return nil; case .spotify, .youtube: return -14; case .apple: return -16 }
    }
    /// Quiet tracks are turned up (within their true-peak headroom) on Spotify and Apple Music, never on YouTube.
    var boosts: Bool { self != .youtube }

    var note: String {
        switch self {
        case .off: return ""
        case .spotify: return "Spotify (réglage « Normal ») : −14 LUFS. Les morceaux trop forts sont baissés, les plus calmes sont montés sans dépasser −1 dBTP."
        case .apple: return "Apple Music (Sound Check) : −16 LUFS. Les morceaux trop forts sont baissés, les plus calmes sont montés dans la limite de leur marge de crête."
        case .youtube: return "YouTube : −14 LUFS. Les morceaux trop forts sont baissés, les plus calmes ne sont jamais montés."
        }
    }

    /// Gain in dB the platform would apply to a track.
    func gainDb(for m: LoudnessResult?) -> Double {
        guard let target, let m, m.lufs.isFinite else { return 0 }
        var g = target - m.lufs
        if g > 0 { g = boosts ? min(g, max(0, -1 - m.truePeak)) : 0 }
        return g
    }
}

enum Format {
    /// "3:07"
    static func time(_ s: Double) -> String {
        let s = max(0, s.isFinite ? s : 0)
        let m = Int(s / 60), r = Int(s.truncatingRemainder(dividingBy: 60))
        return "\(m):" + (r < 10 ? "0\(r)" : "\(r)")
    }
    /// French number with one decimal and a real minus sign: "−9,8", "+2,0", "−∞"
    static func db(_ v: Double, signed: Bool = false) -> String {
        guard v.isFinite else { return "−∞" }
        let a = (abs(v) * 10).rounded() / 10
        var s = String(format: "%.1f", a).replacingOccurrences(of: ".", with: ",")
        if v < 0 && s != "0,0" { s = "−" + s } else if signed && v > 0 && s != "0,0" { s = "+" + s }
        return s
    }
    /// "48 kHz", "44,1 kHz"
    static func khz(_ rate: Double) -> String {
        let k = rate / 1000
        let s = k == k.rounded() ? String(Int(k)) : String(format: "%.1f", k).replacingOccurrences(of: ".", with: ",")
        return s + " kHz"
    }
}
