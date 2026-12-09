import CoreLocation
import SwiftUI

/// Essai (option 2) : coller des liens Instagram, TikTok, Google Maps… et voir, pour chacun,
/// si un lieu est trouvé. Donne le taux de réussite par app, avant de construire « Ajouter à Pinpin ».
struct PlaceFinderTestView: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var location = BoardLocation()
    @AppStorage("placeFinderTest.links") private var input = ""
    @State private var rows: [Row] = []
    @State private var isRunning = false
    @FocusState private var editorFocused: Bool

    struct Row: Identifiable {
        let id = UUID()
        let link: String
        let source: String
        let result: PlaceFinder.Result
    }

    private var links: [String] {
        input.components(separatedBy: .whitespacesAndNewlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { $0.hasPrefix("http") }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.l) {
                HStack {
                    RoundButton(systemImage: "chevron.left", accessibilityLabel: "Retour") { dismiss() }
                    Spacer()
                }
                Text("Trouver un lieu")
                    .pinFont(.boardTitle)
                    .foregroundStyle(.ink)
                Text("Collez des liens partagés depuis Instagram, TikTok ou Google Maps, un par ligne. Pinpin cherche le lieu de chacun, comme le fera « Ajouter à Pinpin ».")
                    .pinFont(.subtitle)
                    .foregroundStyle(.muted)
                    .fixedSize(horizontal: false, vertical: true)

                TextEditor(text: $input)
                    .focused($editorFocused)
                    .font(.system(size: 13, design: .monospaced))
                    .frame(minHeight: 140)
                    .padding(8)
                    .scrollContentBackground(.hidden)
                    .background(.white, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))

                HStack(spacing: Spacing.m) {
                    Button(action: run) {
                        Text(isRunning ? "Recherche… \(rows.count)/\(links.count)" : "Tester \(countLabel(links.count, "lien"))")
                            .pinFont(.bodyStrong)
                            .foregroundStyle(.ink)
                            .frame(maxWidth: .infinity)
                            .frame(height: 52)
                            .background(.pinYellow, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .disabled(isRunning || links.isEmpty)
                    if !rows.isEmpty, !isRunning {
                        ShareLink(item: report) {
                            Image(systemName: "square.and.arrow.up")
                                .foregroundStyle(.ink)
                                .frame(width: 52, height: 52)
                                .background(.white, in: Circle())
                        }
                        .accessibilityLabel("Partager les résultats")
                    }
                }

                if !rows.isEmpty {
                    summary
                    ForEach(rows) { row in
                        rowView(row)
                    }
                }
            }
            .padding(.horizontal, Board.margin)
            .padding(.top, Spacing.s)
            .padding(.bottom, Spacing.xxl)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(.paper)
        .toolbar(.hidden, for: .navigationBar)
        .task { location.start() }
    }

    // MARK: Résultats

    private var bySource: [(source: String, found: Int, total: Int)] {
        let groups = Dictionary(grouping: rows, by: \.source)
        return groups.keys.sorted().map { key in
            let list = groups[key] ?? []
            return (key, list.filter { $0.result.place != nil }.count, list.count)
        }
    }

    private var summary: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(bySource, id: \.source) { item in
                HStack {
                    Text(item.source).pinFont(.bodyStrong)
                    Spacer()
                    Text("\(item.found) / \(item.total) · \(percent(item.found, item.total))")
                        .pinFont(.boardBody)
                }
                .foregroundStyle(.ink)
            }
        }
        .padding(Spacing.l)
        .background(.white, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
    }

    private func rowView(_ row: Row) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Image(systemName: row.result.place == nil ? "xmark.circle.fill" : "checkmark.circle.fill")
                    .foregroundStyle(row.result.place == nil ? Color.pinOrange : Color.pinGreen)
                Text(row.result.place?.name ?? "Aucun lieu trouvé")
                    .pinFont(.bodyStrong)
                    .foregroundStyle(.ink)
            }
            if let place = row.result.place {
                Text([place.address, row.result.method?.rawValue].compactMap { $0 }.joined(separator: " · "))
                    .pinFont(.secondary)
                    .foregroundStyle(.muted)
                if row.result.places.count > 1 {
                    Text("Autres : " + row.result.places.dropFirst().map(\.name).joined(separator: ", "))
                        .pinFont(.secondary)
                        .foregroundStyle(.muted)
                }
            } else {
                Text(row.result.readText.isEmpty ? "Aperçu du lien vide (rien à lire)."
                                                 : "Lu : " + String(row.result.readText.prefix(160)))
                    .pinFont(.secondary)
                    .foregroundStyle(.muted)
            }
            Text(row.link)
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(.muted)
                .lineLimit(1)
                .truncationMode(.middle)
        }
        .padding(Spacing.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.white, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
    }

    // MARK: Actions

    private func run() {
        editorFocused = false
        rows = []
        isRunning = true
        let list = links
        Task {
            for link in list {
                guard let url = URL(string: link) else { continue }
                let result = await PlaceFinder.find(url: url, text: nil, near: location.location)
                rows.append(Row(link: link, source: Self.source(of: url), result: result))
            }
            isRunning = false
        }
    }

    static func source(of url: URL) -> String {
        let host = url.host()?.lowercased() ?? ""
        if host.contains("instagram") { return "Instagram" }
        if host.contains("tiktok") { return "TikTok" }
        if host.contains("goo.gl") || host.contains("google") { return "Google Maps" }
        if host.contains("apple") { return "Apple Plans" }
        return "Autre"
    }

    private func percent(_ found: Int, _ total: Int) -> String {
        total == 0 ? "—" : "\(Int((Double(found) / Double(total) * 100).rounded())) %"
    }

    /// Les résultats en texte, à m'envoyer.
    private var report: String {
        var lines = bySource.map { "\($0.source) : \($0.found)/\($0.total) (\(percent($0.found, $0.total)))" }
        lines.append("")
        for row in rows {
            let read = String(row.result.readText.prefix(200)).replacingOccurrences(of: "\n", with: " ")
            var status: String
            if let place = row.result.place {
                status = "OK \(place.name) — \(place.address ?? "") [\(row.result.method?.rawValue ?? "")]"
                if let query = row.result.matchedQuery { status += " — cherché : « \(query) » — lu : \(read)" }
            } else {
                status = "ÉCHEC — lu : \(read) — essais : \(row.result.queries.joined(separator: " | "))"
            }
            lines.append("\(row.source) · \(row.link)\n  \(status)")
        }
        return lines.joined(separator: "\n")
    }
}
