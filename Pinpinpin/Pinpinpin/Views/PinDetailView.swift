import MapKit
import SwiftData
import SwiftUI

/// Détail d'un pin : modification, ouverture dans Plans, partage, suppression.
struct PinDetailView: View {
    @Bindable var pin: Pin

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Query(sort: \PinCategory.name) private var categories: [PinCategory]

    @State private var confirmDelete = false

    var body: some View {
        Form {
            Section {
                Map(initialPosition: .region(MKCoordinateRegion(center: pin.coordinate,
                                                                latitudinalMeters: 500,
                                                                longitudinalMeters: 500))) {
                    Marker(pin.displayTitle,
                           systemImage: pin.category?.symbol ?? "mappin",
                           coordinate: pin.coordinate)
                        .tint(pin.category?.color ?? .red)
                }
                .frame(height: 200)
                .listRowInsets(EdgeInsets())
            }

            Section {
                TextField("Nom", text: $pin.title, prompt: Text(pin.address ?? "Nom du lieu"))
                Picker("Pinlist", selection: $pin.category) {
                    Text("À trier").tag(PinCategory?.none)
                    ForEach(categories) { category in
                        Label(category.name, systemImage: category.symbol)
                            .tag(Optional(category))
                    }
                }
                TextField("Note", text: $pin.note, axis: .vertical)
                    .lineLimit(2...8)
            }

            Section("Infos") {
                LabeledContent("Adresse", value: pin.address ?? "—")
                LabeledContent("Ajouté", value: pin.createdAt.formatted(date: .abbreviated, time: .shortened))
                LabeledContent("Coordonnées", value: pin.coordinateString)
                    .textSelection(.enabled)
            }

            Section {
                Button {
                    openURL(pin.appleMapsURL)
                } label: {
                    Label("Ouvrir dans Plans", systemImage: "arrow.triangle.turn.up.right.diamond")
                }
                ShareLink(item: PinPackageFile(name: pin.displayTitle, package: PinPackage(pins: [pin])),
                          preview: SharePreview(pin.displayTitle)) {
                    Label("Partager avec un ami Pinpinpin", systemImage: "square.and.arrow.up")
                }
                ShareLink(item: pin.appleMapsURL,
                          subject: Text(pin.displayTitle),
                          message: Text("📍 \(pin.displayTitle)")) {
                    Label("Partager le lien Plans", systemImage: "link")
                }
            }

            Section {
                Button("Supprimer ce pin", role: .destructive) {
                    confirmDelete = true
                }
            }
        }
        .contentMargins(.bottom, Spacing.tabBarClearance, for: .scrollContent)
        .navigationTitle(pin.displayTitle)
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog("Supprimer ce pin ?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Supprimer", role: .destructive) {
                context.delete(pin)
                try? context.save()
                dismiss()
            }
        }
    }
}
