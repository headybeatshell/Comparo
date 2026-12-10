import CoreLocation
import Foundation
import LinkPresentation
import MapKit

/// Retrouve un lieu à partir de ce qu'une autre app partage : un lien (Apple Plans, Google Maps,
/// Instagram, TikTok…) et parfois du texte. Sert à l'extension « Ajouter à Pinpin ».
///
/// 1. Lien de carte : le lieu est dans le lien (après redirection pour les liens courts).
/// 2. Sinon : on lit l'aperçu du lien (titre, légende), on y cherche un nom ou une adresse,
///    puis on lance la recherche de lieux d'Apple.
enum PlaceFinder {
    struct Place: Hashable {
        let name: String
        let address: String?
        let latitude: Double
        let longitude: Double
        /// Type de lieu Apple (`MKPointOfInterestCategory`), pour suggérer la Pinlist.
        let category: String?

        var coordinate: CLLocationCoordinate2D { .init(latitude: latitude, longitude: longitude) }
    }

    enum Method: String {
        case appleMaps = "lien Apple Plans"
        case googleMaps = "lien Google Maps"
        case search = "recherche dans le texte"
    }

    struct Result {
        /// Le lieu retenu, puis jusqu'à 3 autres possibles (« Pas le bon ? »).
        var places: [Place] = []
        var method: Method?
        /// Image de l'aperçu (photo du post), si elle existe.
        var imageURL: URL?
        /// Le texte lu (titre, légende), et les recherches essayées : pour comprendre un échec.
        var readText: String = ""
        var queries: [String] = []
        /// La recherche qui a trouvé le lieu.
        var matchedQuery: String?

        var place: Place? { places.first }
    }

    /// Cherche le lieu. `near` : la position de l'utilisateur, pour privilégier les résultats proches.
    static func find(url: URL?, text: String?, near: CLLocation? = nil) async -> Result {
        var result = Result()
        let links = ([url].compactMap { $0 } + detectLinks(in: text ?? ""))

        // 1. Liens de carte : le lieu est dans le lien.
        var resolvedLinks: [URL] = []
        for link in links {
            let resolved = await resolveRedirects(link)
            resolvedLinks.append(resolved)
            if let found = await placeFromMapLink(resolved, near: near) {
                result.places = found.places
                result.method = found.method
                return result
            }
        }

        // 2. Aperçu du lien : titre et légende du post.
        var pieces: [String] = []
        if let text, !text.isEmpty { pieces.append(text) }
        if let link = resolvedLinks.first {
            let preview = await preview(of: link, original: links.first)
            pieces += preview.texts
            result.imageURL = preview.imageURL
        }
        result.readText = pieces.joined(separator: "\n")

        // Comptes Instagram mentionnés : leur nom affiché (« @baladessonores » → « Balades Sonores »).
        var names: [String: String] = [:]
        if resolvedLinks.contains(where: { $0.host()?.lowercased().hasSuffix("instagram.com") == true }) {
            for handle in mentions(in: captions(in: result.readText)).prefix(3) {
                guard let profile = URL(string: "https://www.instagram.com/\(handle)/") else { continue }
                let texts = await preview(of: profile).texts
                if let name = texts.lazy.compactMap({ displayName(in: $0) }).first { names[handle.lowercased()] = name }
            }
        }

        // 3. Recherche de lieux d'Apple avec les noms et adresses trouvés.
        let list = candidates(in: result.readText, names: names)
        result.queries = list.map(\.query)
        for candidate in list {
            let query = candidate.query
            // Un nom ne doit pas tomber sur une rue qui lui ressemble (« Fondation » → « Rue de la Fondation ») :
            // seules les adresses écrites comme telles cherchent aussi parmi les rues.
            var places = await search(query, near: near, includeAddresses: looksLikeAddress(candidate.key))
                .filter { matches(candidate.key, $0) }
            if !places.isEmpty {
                // Trouvé par l'adresse : le lieu nommé dans le texte s'y trouve peut-être
                // (« 📍 26 Av. de la Porte d'Ivry » + « @yukga.paris » → le restaurant, pas la rue).
                if looksLikeAddress(candidate.key), let spot = places.first {
                    let here = CLLocation(latitude: spot.latitude, longitude: spot.longitude)
                    for other in list where !looksLikeAddress(other.key) && other.key == other.query {
                        let named = await search(other.key, near: here, radius: 1_000, includeAddresses: false)
                            .filter { matches(other.key, $0)
                                && here.distance(from: CLLocation(latitude: $0.latitude, longitude: $0.longitude)) < 120 }
                        if let place = named.first { places.insert(place, at: 0); break }
                    }
                }
                result.places = Array(places.prefix(4))
                result.method = .search
                result.matchedQuery = query
                return result
            }
        }
        return result
    }

    // MARK: - Liens de carte

    private static func placeFromMapLink(_ url: URL, near: CLLocation?) async -> (places: [Place], method: Method)? {
        guard let host = url.host()?.lowercased() else { return nil }
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func item(_ name: String) -> String? {
            items.first { $0.name == name }?.value?.trimmingCharacters(in: .whitespaces)
        }

        if host.contains("maps.apple") {
            let name = item("name") ?? item("q")
            let address = item("address")
            if let coordinate = coordinate(from: item("coordinate") ?? item("ll") ?? item("sll")) {
                let places = await placesAround(coordinate, name: name, address: address)
                return (places, .appleMaps)
            }
            if let query = [name, address].compactMap({ $0 }).joined(separator: " ").nilIfEmpty {
                let places = await search(query, near: near)
                return places.isEmpty ? nil : (Array(places.prefix(4)), .appleMaps)
            }
            return nil
        }

        if host.contains("google.") && (url.path().contains("/maps") || host.hasPrefix("maps.")) {
            let path = url.absoluteString.removingPercentEncoding ?? url.absoluteString
            // Nom : /maps/place/<Nom>/…
            var name: String?
            if let range = path.range(of: "/place/") {
                name = path[range.upperBound...].split(separator: "/").first
                    .map { $0.replacingOccurrences(of: "+", with: " ") }
            }
            name = name ?? item("q").flatMap { coordinate(from: $0) == nil ? $0 : nil } ?? item("query")
            // Coordonnées du lieu (!3d…!4d…), sinon du centre de la carte (@lat,lon), sinon q=lat,lon.
            let placeCoordinate = firstMatch(#"!3d(-?\d+\.\d+)!4d(-?\d+\.\d+)"#, in: path)
                .flatMap { coordinate(from: "\($0[0]),\($0[1])") }
            let viewCoordinate = firstMatch(#"@(-?\d+\.\d+),(-?\d+\.\d+)"#, in: path)
                .flatMap { coordinate(from: "\($0[0]),\($0[1])") }
            if let coordinate = placeCoordinate ?? coordinate(from: item("q") ?? item("query")) ?? viewCoordinate {
                let places = await placesAround(coordinate, name: name, address: nil)
                return (places, .googleMaps)
            }
            if let name, !name.isEmpty {
                let places = await search(name, near: near)
                return places.isEmpty ? nil : (Array(places.prefix(4)), .googleMaps)
            }
        }
        return nil
    }

    /// Un lieu à ces coordonnées : on cherche le nom autour pour avoir l'adresse et le type,
    /// sinon on garde le point tel quel.
    private static func placesAround(_ coordinate: CLLocationCoordinate2D, name: String?, address: String?) async -> [Place] {
        let here = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
        if let name, !name.isEmpty {
            let found = await search(name, near: here, radius: 2_000)
                .filter { here.distance(from: CLLocation(latitude: $0.latitude, longitude: $0.longitude)) < 300 }
            if !found.isEmpty { return Array(found.prefix(4)) }
        }
        var fallbackAddress = address
        if fallbackAddress == nil { fallbackAddress = await reverseAddress(here) }
        return [Place(name: name ?? fallbackAddress ?? "Lieu partagé", address: fallbackAddress,
                      latitude: coordinate.latitude, longitude: coordinate.longitude, category: nil)]
    }

    /// Adresse lisible d'un point (« 12 Rue de la Paix, Paris »). Comme `LocationService.address`,
    /// recopiée ici pour que l'extension « Ajouter à Pinpin » n'ait besoin que de ce fichier.
    private static func reverseAddress(_ location: CLLocation) async -> String? {
        guard let placemark = try? await CLGeocoder().reverseGeocodeLocation(location).first else { return nil }
        var parts: [String] = []
        if let name = placemark.name { parts.append(name) }
        if let city = placemark.locality, !parts.contains(city) { parts.append(city) }
        return parts.isEmpty ? nil : parts.joined(separator: ", ")
    }

    // MARK: - Lien vidéo ou audio

    /// Titre, auteur et image d'un lien vidéo ou audio. Aucune recherche de lieu.
    struct MediaPreview {
        var title: String?
        var author: String?
        var imageURL: URL?
    }

    /// Service oEmbed de l'origine quand il existe (titre et auteur fiables), sinon les balises de la page.
    static func mediaPreview(of url: URL) async -> MediaPreview {
        var preview = MediaPreview()
        let link = await resolveRedirects(url)
        let host = link.host()?.lowercased() ?? ""
        let services: [(host: String, endpoint: String)] = [
            ("youtube.com", "https://www.youtube.com/oembed?format=json"),
            ("youtu.be", "https://www.youtube.com/oembed?format=json"),
            ("vimeo.com", "https://vimeo.com/api/oembed.json"),
            ("dailymotion.com", "https://www.dailymotion.com/services/oembed?format=json"),
            ("spotify.com", "https://open.spotify.com/oembed"),
            ("soundcloud.com", "https://soundcloud.com/oembed?format=json"),
        ]
        if let service = services.first(where: { host == $0.host || host.hasSuffix("." + $0.host) }),
           var components = URLComponents(string: service.endpoint) {
            components.queryItems = (components.queryItems ?? []) + [URLQueryItem(name: "url", value: link.absoluteString)]
            if let endpoint = components.url,
               let reply = try? await session.data(from: endpoint),
               let json = try? JSONSerialization.jsonObject(with: reply.0) as? [String: Any] {
                preview.title = (json["title"] as? String)?.nilIfEmpty
                preview.author = (json["author_name"] as? String)?.nilIfEmpty
                preview.imageURL = (json["thumbnail_url"] as? String).flatMap(URL.init(string:))
            }
        }
        if preview.title == nil || preview.imageURL == nil {
            var request = URLRequest(url: link, timeoutInterval: 8)
            request.setValue("fr-FR,fr;q=0.9,en;q=0.5", forHTTPHeaderField: "Accept-Language")
            if let reply = try? await session.data(for: request),
               let html = String(data: reply.0.prefix(2_000_000), encoding: .utf8) {
                if preview.title == nil { preview.title = meta("og:title", in: html) ?? meta("twitter:title", in: html) }
                if preview.imageURL == nil { preview.imageURL = meta("og:image", in: html).flatMap(URL.init(string:)) }
            }
        }
        if preview.title == nil, let metadata = try? await LPMetadataProvider().startFetchingMetadata(for: link) {
            preview.title = metadata.title?.nilIfEmpty
        }
        return preview
    }

    // MARK: - Aperçu du lien

    private struct Preview {
        var texts: [String] = []
        var imageURL: URL?
    }

    private static func preview(of url: URL, original: URL? = nil) async -> Preview {
        var preview = Preview()
        let host = url.host()?.lowercased() ?? ""

        // TikTok : l'API publique oEmbed donne la légende et le compte. Elle veut le lien de la vidéo :
        // on essaie le lien suivi, le lien partagé, puis l'adresse type reconstruite avec le numéro de vidéo.
        if host.contains("tiktok.com") || original?.host()?.lowercased().contains("tiktok.com") == true {
            var tries = [url, original].compactMap { $0 }
            if let id = firstMatch(#"/(?:video|v)/(\d{8,})"#, in: url.absoluteString)?.first,
               let canonical = URL(string: "https://www.tiktok.com/@tiktok/video/\(id)") {
                tries.append(canonical)
            }
            for link in tries {
                guard var components = URLComponents(string: "https://www.tiktok.com/oembed") else { break }
                components.queryItems = [URLQueryItem(name: "url", value: link.absoluteString)]
                guard let oembed = components.url,
                      let reply = try? await session.data(from: oembed),
                      let json = try? JSONSerialization.jsonObject(with: reply.0) as? [String: Any],
                      let title = json["title"] as? String else { continue }
                preview.texts.append(title)
                if let author = json["author_name"] as? String { preview.texts.append(author) }
                if let thumb = json["thumbnail_url"] as? String { preview.imageURL = URL(string: thumb) }
                break
            }
        }

        // Balises de la page (og:title, og:description, og:image).
        var request = URLRequest(url: url, timeoutInterval: 8)
        request.setValue("fr-FR,fr;q=0.9,en;q=0.5", forHTTPHeaderField: "Accept-Language")
        if let reply = try? await session.data(for: request),
           let html = String(data: reply.0.prefix(2_000_000), encoding: .utf8) {
            // TikTok : le lieu tagué sur la vidéo (« poi ») et la légende, dans les données de la page.
            if host.contains("tiktok.com") {
                if let name = jsonString(after: #""poi(?:Info)?"\s*:\s*\{[^{}]*?"name"\s*:\s*""#, in: html) {
                    let address = jsonString(after: #""poi(?:Info)?"\s*:\s*\{[^{}]*?"address"\s*:\s*""#, in: html)
                    preview.texts.insert("📍 " + [name, address].compactMap { $0 }.joined(separator: ", "), at: 0)
                }
                if let caption = jsonString(after: #""desc"\s*:\s*""#, in: html) { preview.texts.append(caption) }
            }
            for property in ["og:title", "og:description", "twitter:title", "twitter:description", "description"] {
                if let value = meta(property, in: html) { preview.texts.append(value) }
            }
            if preview.imageURL == nil, let image = meta("og:image", in: html) {
                preview.imageURL = URL(string: image)
            }
            if let title = firstMatch(#"<title[^>]*>([^<]{3,300})</title>"#, in: html)?.first {
                preview.texts.append(decodeEntities(title))
            }
        }

        // Aperçu d'Apple, en dernier recours (titre seulement).
        if preview.texts.isEmpty, let metadata = try? await LPMetadataProvider().startFetchingMetadata(for: url),
           let title = metadata.title {
            preview.texts.append(title)
        }
        preview.texts = preview.texts.reduce(into: []) { list, text in
            if !list.contains(text) { list.append(text) }
        }
        return preview
    }

    /// La chaîne JSON qui suit `prefix` (`prefix` finit juste avant le guillemet ouvrant inclus), décodée.
    private static func jsonString(after prefix: String, in html: String) -> String? {
        guard let raw = firstMatch(prefix + #"((?:[^"\\]|\\.){2,400})""#, in: html)?.first,
              let data = ("\"" + raw + "\"").data(using: .utf8),
              let value = try? JSONSerialization.jsonObject(with: data, options: .fragmentsAllowed) as? String,
              !value.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
        return value
    }

    private static func meta(_ property: String, in html: String) -> String? {
        let name = NSRegularExpression.escapedPattern(for: property)
        let patterns = [
            #"<meta[^>]+(?:property|name)=["']"# + name + #"["'][^>]*content=["']([^"']*)["']"#,
            #"<meta[^>]+content=["']([^"']*)["'][^>]*(?:property|name)=["']"# + name + #"["']"#,
        ]
        for pattern in patterns {
            if let value = firstMatch(pattern, in: html)?.first, !value.isEmpty {
                return decodeEntities(value)
            }
        }
        return nil
    }

    // MARK: - Noms et adresses dans un texte

    /// Ce qu'on va chercher, du plus sûr au moins sûr.
    /// Le résultat ressemble à ce qu'on a cherché : un mot du nom (ou de l'adresse) se retrouve dans la
    /// recherche, ou l'inverse (« papiertigram » ↔ « Papier Tigre »). Écarte les résultats sans rapport
    /// que la recherche d'Apple renvoie faute de mieux (un aéroport au Mexique pour une légende vague).
    static func matches(_ query: String, _ place: Place) -> Bool {
        func folded(_ text: String) -> String {
            text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
        }
        if looksLikeAddress(query) {
            // Une adresse : même numéro (« 3 av. Trudaine » n'est pas « 39 Avenue Trudaine ») et même voie.
            let number = firstMatch(#"(\d{1,4})"#, in: query)?.first
            let address = folded([place.name, place.address].compactMap { $0 }.joined(separator: " "))
            if let number, firstMatch(#"(?<!\d)"# + number + #"(?!\d)"#, in: address) == nil { return false }
            let stop: Set<String> = ["rue", "avenue", "boulevard", "place", "quai", "les", "des", "paris"]
            let words = folded(query).components(separatedBy: CharacterSet.letters.inverted)
                .filter { $0.count >= 4 && !stop.contains($0) }
            return words.isEmpty || words.contains { address.contains($0) }
        }
        // Un nom : les deux noms, sans espaces ni accents, ont une longue partie commune
        // (« papiertigram » ↔ « Papier Tigre » oui ; « Bom Bom » ↔ « Phở Bờm » non).
        let asked = folded(query).filter { $0.isLetter || $0.isNumber }
        let name = folded(place.name).filter { $0.isLetter || $0.isNumber }
        guard !asked.isEmpty, !name.isEmpty else { return false }
        if asked.contains(name) || name.contains(asked) { return min(asked.count, name.count) >= 3 }
        let common = longestCommonRun(Array(asked), Array(name))
        return common >= 5 && Double(common) >= 0.6 * Double(min(asked.count, name.count))
    }

    private static func longestCommonRun(_ a: [Character], _ b: [Character]) -> Int {
        var best = 0
        var previous = [Int](repeating: 0, count: b.count + 1)
        for i in 1...a.count {
            var current = [Int](repeating: 0, count: b.count + 1)
            for j in 1...b.count where a[i - 1] == b[j - 1] {
                current[j] = previous[j - 1] + 1
                best = max(best, current[j])
            }
            previous = current
        }
        return best
    }

    /// Une adresse écrite (« 22 rue de Colombes, Asnières »).
    private static let addressPattern = #"\d{1,4}\s?(?:bis|ter)?,?\s+(?:rue|avenue|av\.?|boulevard|bd|place|pl\.?|quai|allée|chemin|impasse|cours|passage|route|street|st\.?|road|calle|rua|via)\s+[^\n#@|•]{3,60}"#

    /// La recherche porte sur une adresse : elle peut alors renvoyer une rue.
    static func looksLikeAddress(_ query: String) -> Bool {
        firstMatch("(?i)" + addressPattern, in: query) != nil
    }

    /// Nom affiché d'un compte (« Fondation Louis Vuitton (@fondationlv) • Instagram… » → « Fondation Louis Vuitton »).
    static func displayName(in line: String) -> String? {
        firstMatch(#"^\s*([^()•|@\n]{3,60}?)\s*\(@[A-Za-z0-9_.]+\)"#, in: line)?.first
            .map { $0.trimmingCharacters(in: .whitespaces.union(.symbols).union(.punctuationCharacters)) }
            .flatMap { $0.count >= 3 ? $0 : nil }
    }

    /// Comptes mentionnés, sans les crédits photo (« 📸 @compte », « photo @compte »).
    static func mentions(in caption: String) -> [String] {
        var list: [String] = []
        for match in allMatches(#"(?i)(📸|📷|🎥|photo\w*\s*:?|credit\w*\s*:?|crédit\w*\s*:?|\bby)?\s*@([A-Za-z0-9_.]{3,30})"#, in: caption, groups: [1, 2]) {
            guard match[0].isEmpty else { continue }
            let handle = match[1].trimmingCharacters(in: CharacterSet(charactersIn: "."))
            if !list.contains(where: { $0.caseInsensitiveCompare(handle) == .orderedSame }) { list.append(handle) }
        }
        return list
    }

    struct Candidate: Equatable {
        /// Ce qu'on demande à la recherche (« Saao Paris 10e »).
        let query: String
        /// Ce à quoi le résultat doit ressembler (« Saao »).
        let key: String
    }

    /// Un quartier ou une ville seuls (« Paris, 10e », « 75011 », « Lyon ») : un contexte, pas un lieu.
    static func isLocality(_ text: String) -> Bool {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
        if value.split(separator: " ").count > 4 { return false }
        if firstMatch(#"(?:^|[\s,])\d{1,2}\s?(?:e|è|ème|eme|er|th|st|nd|rd)\b"#, in: value) != nil { return true }
        if firstMatch(#"^\D*\b\d{5}\b\D*$"#, in: value) != nil { return true }
        let cities: Set<String> = ["paris", "lyon", "marseille", "bordeaux", "lille", "nantes", "toulouse", "nice",
                                   "montpellier", "strasbourg", "rennes", "london", "londres", "new york", "nyc",
                                   "barcelona", "barcelone", "madrid", "lisbonne", "lisbon", "lisboa", "rome",
                                   "roma", "berlin", "amsterdam", "bruxelles", "brussels", "tokyo", "france"]
        let folded = value.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
        return cities.contains(folded) || cities.contains(folded.components(separatedBy: ",").first?
            .trimmingCharacters(in: .whitespaces) ?? "") && folded.split(separator: " ").count <= 2
    }

    static func candidates(in text: String, names: [String: String] = [:]) -> [Candidate] {
        var list: [Candidate] = []
        var locality: String?
        func clean(_ value: String?) -> String? {
            guard var value = value?.trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters).union(.symbols)),
                  value.count >= 3 else { return nil }
            if value.count > 80 { value = String(value.prefix(80)) }
            return value
        }
        func add(_ raw: String?, withLocality: Bool = false) {
            guard let value = clean(raw) else { return }
            var queries = [value]
            if withLocality, let locality, !value.localizedCaseInsensitiveContains(locality) {
                queries.insert(value + " " + locality, at: 0)
            }
            for query in queries where !list.contains(where: { $0.query.caseInsensitiveCompare(query) == .orderedSame }) {
                list.append(Candidate(query: query, key: value))
            }
        }
        let caption = captions(in: text)
        let lines = caption.components(separatedBy: .newlines)

        // Après 📍 ou 📌 : presque toujours le lieu… sauf si ce n'est qu'un quartier (« 📍 Paris, 10e »),
        // qui sert alors de contexte aux autres recherches.
        var pinned: [String] = []
        for line in lines {
            for marker in ["📍", "📌", "🏠", "🗺"] {
                guard let range = line.range(of: marker),
                      let after = clean(line[range.upperBound...]
                        .split(whereSeparator: { "|•#\n".contains($0) }).first.map(String.init)) else { continue }
                if isLocality(after) { locality = locality ?? after } else { pinned.append(after) }
            }
        }

        // Page d'un compte (pas un post) : son nom est le meilleur indice.
        let isProfile = text.contains("Photos et vidéos Instagram") || text.contains("Instagram photos and videos")
        if isProfile { for line in lines { add(displayName(in: line)) } }
        for value in pinned { add(value, withLocality: !looksLikeAddress(value)) }
        // Une adresse (« 22 rue de Colombes, Asnières »).
        for match in allMatches(addressPattern, in: caption) { add(match) }
        // « chez X », « at X » (un nom avec majuscule, pas « vous cherchez où… »).
        for match in allMatches(#"(?:\b[Cc]hez|\b[Aa]t)\s+([A-ZÀ-Ý][\p{L}'’&\- ]{2,40})"#, in: caption, group: 1) {
            add(match, withLocality: true)
        }
        // Comptes mentionnés : leur nom affiché s'il est connu, sinon le compte (@la_fabrique → « la fabrique »).
        for handle in mentions(in: caption) {
            add(names[handle.lowercased()], withLocality: true)
            if handle.count >= 4 {
                add(handle.replacingOccurrences(of: "_", with: " ").replacingOccurrences(of: ".", with: " "),
                    withLocality: true)
            }
        }
        // Nom affiché d'un compte, puis auteur du post (« MY HOMIE | BRUNCH sur Instagram: … » → « MY HOMIE »).
        for line in lines { add(displayName(in: line), withLocality: true) }
        for line in text.components(separatedBy: .newlines) {
            if let author = firstMatch(#"^\s*(.{3,60}?)\s+(?:sur|on)\s+Instagram\s*:"#, in: line)?.first {
                add(author.components(separatedBy: "|").first, withLocality: true)
            }
        }
        // Mots-dièse qui ne sont ni une ville ni un mot courant (« #bambini #paris #restaurant » → « bambini »).
        let common: Set<String> = ["restaurant", "restaurants", "resto", "food", "foodie", "foodporn", "parisfood",
                                   "foodparis", "foryou", "foryoupage", "fyp", "fy", "viral", "trending", "brunch",
                                   "bar", "cafe", "coffee", "cocktail", "cocktails", "pizza", "burger", "sushi",
                                   "travel", "voyage", "bonneadresse", "bonnesadresses", "sortiesparis", "sortir",
                                   "tiktokfood", "pourtoi", "instafood", "yummy", "miam", "bonplan", "barbecue",
                                   "restaurantparis", "parisrestaurant", "date", "weekend", "aperitif", "apero"]
        let tags = allMatches(#"#([\p{L}0-9_]{3,30})"#, in: caption, group: 1)
        for tag in tags where isLocality(tag) { locality = locality ?? tag }
        for match in tags {
            let tag = match.lowercased()
            if !isLocality(tag), !common.contains(tag), !tag.hasPrefix("coupe"), !tag.hasPrefix("food") {
                add(match.replacingOccurrences(of: "_", with: " "), withLocality: true)
            }
        }
        // Dernier recours : la première ligne de la légende (sans les mots-dièse).
        add(lines.first { $0.count >= 4 && !isLocality($0) }
            .map { $0.replacingOccurrences(of: #"#[\p{L}0-9_]+"#, with: "", options: .regularExpression) })
        return Array(list.prefix(8))
    }

    /// Retire l'enrobage des aperçus (« 123 likes, 4 comments - compte le 3 mars : "légende" »).
    private static func captions(in text: String) -> String {
        var parts: [String] = []
        for line in text.components(separatedBy: .newlines) {
            if let quoted = firstMatch(#"[:：]\s*[\"“«](.+)[\"”»]\s*\.?$"#, in: line)?.first {
                parts.append(quoted)
            } else {
                parts.append(line)
            }
        }
        return parts.joined(separator: "\n")
            .replacingOccurrences(of: " on Instagram", with: "")
            .replacingOccurrences(of: " sur Instagram", with: "")
            .replacingOccurrences(of: "| TikTok", with: "")
    }

    // MARK: - Recherche de lieux d'Apple

    static func search(_ query: String, near: CLLocation?, radius: CLLocationDistance = 50_000,
                       includeAddresses: Bool = true) async -> [Place] {
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = query
        request.resultTypes = includeAddresses ? [.pointOfInterest, .address] : [.pointOfInterest]
        if let near {
            request.region = MKCoordinateRegion(center: near.coordinate,
                                                latitudinalMeters: radius, longitudinalMeters: radius)
        }
        guard let response = try? await MKLocalSearch(request: request).start() else { return [] }
        return response.mapItems.map { item in
            let mark = item.placemark
            let street = [mark.subThoroughfare, mark.thoroughfare].compactMap { $0 }.joined(separator: " ")
            let address = [street.nilIfEmpty, mark.locality].compactMap { $0 }.joined(separator: ", ")
            return Place(name: item.name ?? address, address: address.nilIfEmpty,
                         latitude: mark.coordinate.latitude, longitude: mark.coordinate.longitude,
                         category: item.pointOfInterestCategory?.rawValue)
        }
    }

    // MARK: - Outils

    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 8
        // Comme Safari sur iPhone : sinon certains sites (TikTok) renvoient vers leur page d'accueil.
        configuration.httpAdditionalHeaders = [
            "Accept-Language": "fr-FR,fr;q=0.9,en;q=0.5",
            "User-Agent": "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 "
                + "(KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1",
        ]
        return URLSession(configuration: configuration)
    }()

    /// Suit les redirections (liens courts maps.app.goo.gl, vm.tiktok.com…), et la page de consentement de Google.
    private static func resolveRedirects(_ url: URL) async -> URL {
        let host = url.host()?.lowercased() ?? ""
        let short = ["goo.gl", "maps.app.goo.gl", "g.co", "vm.tiktok.com", "vt.tiktok.com", "maps.apple", "apple.co",
                     // Liens courts des apps de musique et de vidéo.
                     "spotify.link", "deezer.page.link", "link.deezer.com", "on.soundcloud.com", "snd.sc", "dai.ly"]
        // Liens de partage qui redirigent vers le post (instagram.com/share/…, tiktok.com/t/…).
        let sharePath = (host.hasSuffix("instagram.com") && url.path().hasPrefix("/share/"))
            || (host.hasSuffix("tiktok.com") && url.path().hasPrefix("/t/"))
        guard sharePath || short.contains(where: { host == $0 || host.hasSuffix("." + $0) || host.hasPrefix($0) }) else { return url }
        var request = URLRequest(url: url, timeoutInterval: 8)
        request.httpMethod = "GET"
        let recorder = RedirectRecorder()
        guard let reply = try? await session.data(for: request, delegate: recorder), var final = reply.1.url else { return url }
        // Une étape de la redirection a souvent le vrai lien de la vidéo, même si la fin renvoie à l'accueil.
        if let video = (recorder.urls + [final]).last(where: { firstMatch(#"/(?:video|v)/\d{8,}"#, in: $0.absoluteString) != nil }) {
            final = video
        }
        if final.path().count <= 1, host.contains("tiktok") || host.contains("instagram") { return url }
        if final.host()?.contains("consent.google") == true,
           let next = URLComponents(url: final, resolvingAgainstBaseURL: false)?
            .queryItems?.first(where: { $0.name == "continue" })?.value,
           let nextURL = URL(string: next) {
            final = nextURL
        }
        return final
    }

    private static func detectLinks(in text: String) -> [URL] {
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else { return [] }
        return detector.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap(\.url)
    }

    private static func coordinate(from value: String?) -> CLLocationCoordinate2D? {
        guard let value else { return nil }
        let parts = value.split(separator: ",").map { Double($0.trimmingCharacters(in: .whitespaces)) }
        guard parts.count >= 2, let lat = parts[0], let lon = parts[1],
              abs(lat) <= 90, abs(lon) <= 180, !(lat == 0 && lon == 0) else { return nil }
        return CLLocationCoordinate2D(latitude: lat, longitude: lon)
    }

    private static func firstMatch(_ pattern: String, in text: String) -> [String]? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
        return (1..<max(match.numberOfRanges, 1)).compactMap { index in
            Range(match.range(at: index), in: text).map { String(text[$0]) }
        }
    }

    private static func allMatches(_ pattern: String, in text: String, groups: [Int]) -> [[String]] {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        return regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).map { match in
            groups.map { Range(match.range(at: $0), in: text).map { String(text[$0]) } ?? "" }
        }
    }

    private static func allMatches(_ pattern: String, in text: String, group: Int = 0) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        return regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { match in
            Range(match.range(at: group), in: text).map { String(text[$0]) }
        }
    }

    private static func decodeEntities(_ text: String) -> String {
        var result = text
        let named = ["&amp;": "&", "&quot;": "\"", "&#39;": "'", "&apos;": "'", "&lt;": "<", "&gt;": ">", "&nbsp;": " "]
        for (entity, value) in named { result = result.replacingOccurrences(of: entity, with: value) }
        // &#233; et &#xE9;
        for match in allMatches(#"&#(x?)([0-9a-fA-F]+);"#, in: result).reversed() {
            let hex = match.hasPrefix("&#x") || match.hasPrefix("&#X")
            let digits = match.dropFirst(hex ? 3 : 2).dropLast()
            if let code = UInt32(digits, radix: hex ? 16 : 10), let scalar = Unicode.Scalar(code) {
                result = result.replacingOccurrences(of: match, with: String(Character(scalar)))
            }
        }
        return result
    }
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}

/// Note chaque étape d'une redirection.
private final class RedirectRecorder: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    private let lock = NSLock()
    private var steps: [URL] = []

    var urls: [URL] { lock.withLock { steps } }

    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest) async -> URLRequest? {
        if let url = request.url { lock.withLock { steps.append(url) } }
        return request
    }
}
