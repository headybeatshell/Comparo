import CoreLocation
import SwiftUI

/// « Ajouter un lieu » : donne un lieu à un pin qui n'en a pas (vidéo, titre…).
/// Recherche de lieux et d'adresses d'Apple, autour de soi.
struct AddPlaceSheet: View {
    let pin: Pin
    let onDone: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var results: [PlaceFinder.Place] = []
    @State private var searching = false
    @FocusState private var focused: Bool
    private let here = CLLocationManager().location

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.l) {
            HStack {
                Text("Ajouter un lieu")
                    .pinFont(.cardTitle)
                    .foregroundStyle(.ink)
                Spacer()
                RoundButton(systemImage: "xmark", style: .card, accessibilityLabel: "Fermer") { dismiss() }
            }

            HStack(spacing: Spacing.s) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.muted)
                TextField("Nom du lieu ou adresse", text: $query)
                    .pinFont(.boardBody)
                    .foregroundStyle(.ink)
                    .focused($focused)
                    .submitLabel(.search)
                    .autocorrectionDisabled()
                if searching { ProgressView() }
            }
            .padding(.horizontal, Spacing.l)
            .frame(minHeight: 52)
            .background(Color.card, in: Capsule())

            ScrollView {
                VStack(spacing: Spacing.s) {
                    ForEach(results, id: \.self) { place in
                        Button { choose(place) } label: { row(place) }
                            .buttonStyle(.plain)
                    }
                    if !searching, results.isEmpty, query.trimmingCharacters(in: .whitespaces).count >= 3 {
                        Text("Aucun lieu trouvé.")
                            .pinFont(.boardBody)
                            .foregroundStyle(.muted)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.top, Spacing.s)
                    }
                }
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .padding(.horizontal, Spacing.screen)
        .padding(.top, Spacing.xl)
        .background(Color.paper.ignoresSafeArea())
        .tint(.ink)
        .onAppear { focused = true }
        .task(id: query) {
            let text = query.trimmingCharacters(in: .whitespaces)
            guard text.count >= 3 else {
                results = []
                return
            }
            // Attend que la saisie s'arrête un instant.
            try? await Task.sleep(for: .milliseconds(350))
            guard !Task.isCancelled else { return }
            searching = true
            let found = await PlaceFinder.search(text, near: here)
            guard !Task.isCancelled else { return }
            results = Array(found.prefix(8))
            searching = false
        }
    }

    private func row(_ place: PlaceFinder.Place) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(place.name)
                .pinFont(.bodyStrong)
                .foregroundStyle(.ink)
                .lineLimit(1)
            if let address = place.address, address != place.name {
                Text(address)
                    .pinFont(.secondary)
                    .foregroundStyle(.muted)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .padding(.horizontal, Spacing.l)
        .padding(.vertical, Spacing.s)
        .background(Color.card, in: RoundedRectangle(cornerRadius: Radius.field, style: .continuous))
        .contentShape(Rectangle())
    }

    private func choose(_ place: PlaceFinder.Place) {
        pin.latitude = place.latitude
        pin.longitude = place.longitude
        pin.address = place.address ?? place.name
        if pin.placeKind == nil { pin.placeKind = place.category }
        pin.hasLocation = true
        onDone()
        dismiss()
    }
}
