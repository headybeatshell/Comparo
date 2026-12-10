import Foundation

/// Lien vidéo ou audio, reconnu d'après son domaine, avant toute recherche de lieu.
/// Tout autre lien (Instagram, TikTok, Google Maps, sites…) reste un lieu.
struct MediaLink: Equatable {
    enum Kind: String, Codable {
        case video, audio

        /// « Vidéo », « Titre »
        var label: String { self == .video ? "Vidéo" : "Titre" }
        /// Illustration de repli, et sa version en bandeau pour la feuille de partage.
        var illustration: String { self == .video ? "play" : "cd" }
        var banner: String { self == .video ? "play-bandeau" : "cd-bandeau" }
        /// Lilas pour la vidéo, orange pour l'audio.
        var colorHex: String { self == .video ? "#D9B8F3" : "#EE5E37" }
    }

    let kind: Kind
    /// « YouTube », « Apple Music »…
    let origin: String

    /// « Une vidéo YouTube », « Un titre Apple Music »
    var sourceLine: String { kind == .video ? "Une vidéo \(origin)" : "Un titre \(origin)" }

    /// Domaine (et ses sous-domaines) → type et origine. Les plus précis d'abord.
    private static let domains: [(domain: String, kind: Kind, origin: String)] = [
        ("music.youtube.com", .audio, "YouTube Music"),
        ("youtube.com", .video, "YouTube"),
        ("youtu.be", .video, "YouTube"),
        ("youtube-nocookie.com", .video, "YouTube"),
        ("vimeo.com", .video, "Vimeo"),
        ("dailymotion.com", .video, "Dailymotion"),
        ("dai.ly", .video, "Dailymotion"),
        ("podcasts.apple.com", .audio, "Podcasts"),
        ("music.apple.com", .audio, "Apple Music"),
        ("open.spotify.com", .audio, "Spotify"),
        ("spotify.link", .audio, "Spotify"),
        ("deezer.com", .audio, "Deezer"),
        ("deezer.page.link", .audio, "Deezer"),
        ("link.deezer.com", .audio, "Deezer"),
        ("soundcloud.com", .audio, "SoundCloud"),
        ("snd.sc", .audio, "SoundCloud"),
    ]

    /// `nil` : pas un lien vidéo ou audio connu (on cherchera un lieu, comme avant).
    static func classify(_ url: URL?) -> MediaLink? {
        guard let host = url?.host()?.lowercased() else { return nil }
        let bare = host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
        guard let match = domains.first(where: { bare == $0.domain || bare.hasSuffix("." + $0.domain) }) else {
            return nil
        }
        return MediaLink(kind: match.kind, origin: match.origin)
    }

    static func classify(_ string: String?) -> MediaLink? {
        classify(string.flatMap(URL.init(string:)))
    }
}
