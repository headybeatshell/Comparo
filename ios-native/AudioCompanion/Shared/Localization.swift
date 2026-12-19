import Foundation

/// Text shown to the user, translated through Localizable.xcstrings.
/// French is the source language: the key is the French text itself, and each interpolated
/// value becomes `%@` (String) or `%lld` (Int) in the key. Only interpolate String or Int values.
/// A string missing from the catalog simply shows in French.
func L(_ value: String.LocalizationValue) -> String { String(localized: value) }

/// The language iOS picked for the app among its localizations (French or English).
enum Lang {
    static let code: String = {
        let c = Bundle.main.preferredLocalizations.first ?? "fr"
        return c.hasPrefix("fr") ? "fr" : "en"
    }()
    static var isFrench: Bool { code == "fr" }

    /// The device's locale when it speaks the app's language, otherwise a neutral one (dates, month names).
    static let locale: Locale = {
        let cur = Locale.current
        if cur.language.languageCode?.identifier == code { return cur }
        return Locale(identifier: code == "fr" ? "fr_FR" : "en_US")
    }()

    /// Number with a fixed count of decimals and the app language's separator: "44,1" / "44.1".
    static func decimal(_ v: Double, _ digits: Int) -> String {
        let s = String(format: "%.\(digits)f", v)
        return isFrench ? s.replacingOccurrences(of: ".", with: ",") : s
    }
}

/// Counts with the right singular or plural ("1 projet", "3 projets" / "1 project", "3 projects").
enum Count {
    static func projects(_ n: Int) -> String { L("\(n) projets") }
    static func versions(_ n: Int) -> String { L("\(n) versions") }
    static func notes(_ n: Int) -> String { L("\(n) notes") }
    static func ideas(_ n: Int) -> String { L("\(n) idées") }
    static func blocks(_ n: Int) -> String { L("\(n) blocs") }
}
