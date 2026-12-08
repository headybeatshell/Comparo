import Foundation

/// Règles des tags : texte libre, sans « # », 32 caractères au plus,
/// sans doublon (« Brunch » et « brunch » sont le même tag).
enum PinTags {
    static let maxLength = 32

    /// Nettoie une saisie : espaces superflus et « # » de tête retirés. `nil` si vide.
    static func normalize(_ raw: String) -> String? {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        while text.hasPrefix("#") { text.removeFirst() }
        text = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        text = String(text.prefix(maxLength))
        return text.isEmpty ? nil : text
    }

    static func same(_ a: String, _ b: String) -> Bool {
        a.compare(b, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
    }

    /// Ajoute un tag (nettoyé) s'il n'y est pas déjà.
    static func adding(_ raw: String, to tags: [String]) -> [String] {
        guard let tag = normalize(raw), !tags.contains(where: { same($0, tag) }) else { return tags }
        return tags + [tag]
    }

    /// Tous les tags utilisés, du plus fréquent au moins fréquent (puis par ordre alphabétique).
    static func all(in pins: [Pin]) -> [String] {
        var counts: [String: (tag: String, count: Int)] = [:]
        for pin in pins {
            for tag in pin.tags {
                let key = tag.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
                counts[key, default: (tag, 0)].count += 1
            }
        }
        return counts.values
            .sorted { $0.count != $1.count ? $0.count > $1.count
                : $0.tag.localizedStandardCompare($1.tag) == .orderedAscending }
            .map(\.tag)
    }
}
