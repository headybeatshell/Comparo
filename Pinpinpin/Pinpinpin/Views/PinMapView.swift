import MapKit
import SwiftData
import SwiftUI

/// Tous les pins sur la carte, filtrables par catégorie.
struct PinMapView: View {
    @EnvironmentObject private var launch: PinLaunchRequest
    @Query(sort: \Pin.createdAt, order: .reverse) private var pins: [Pin]
    @Query(sort: \PinCategory.name) private var categories: [PinCategory]

    @State private var position: MapCameraPosition = .automatic
    @State private var filterID: UUID?
    @State private var selection: UUID?

    private var visiblePins: [Pin] {
        guard let filterID else { return pins }
        return pins.filter { $0.category?.id == filterID }
    }

    private var selectedPin: Binding<Pin?> {
        Binding(
            get: { pins.first { $0.id == selection } },
            set: { if $0 == nil { selection = nil } }
        )
    }

    var body: some View {
        Map(position: $position, selection: $selection) {
            UserAnnotation()
            ForEach(visiblePins) { pin in
                Marker(pin.displayTitle,
                       systemImage: pin.category?.symbol ?? "mappin",
                       coordinate: pin.coordinate)
                    .tint(pin.category?.color ?? .red)
                    .tag(pin.id)
            }
        }
        .mapControls {
            MapUserLocationButton()
            MapCompass()
            MapScaleView()
        }
        .safeAreaInset(edge: .top) { filterBar }
        .overlay(alignment: .bottom) { pinButton }
        .onChange(of: filterID) {
            withAnimation { position = .automatic }
        }
        .sheet(item: selectedPin) { pin in
            NavigationStack {
                PinDetailView(pin: pin)
            }
            .presentationDetents([.medium, .large])
        }
    }

    private var filterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                FilterPill(title: "Tous", symbol: "square.grid.2x2", color: .primary,
                           isSelected: filterID == nil) { filterID = nil }
                ForEach(categories) { category in
                    FilterPill(title: category.name, symbol: category.symbol, color: category.color,
                               isSelected: filterID == category.id) {
                        filterID = (filterID == category.id) ? nil : category.id
                    }
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 8)
        }
        .background(.ultraThinMaterial)
    }

    /// Le gros bouton « pin » flottant, comme le widget.
    private var pinButton: some View {
        Button {
            launch.requestNewPin()
        } label: {
            Image(systemName: "mappin.and.ellipse")
                .font(.system(size: 26, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 68, height: 68)
                .background(Color.accentColor, in: Circle())
                .shadow(color: .black.opacity(0.25), radius: 8, y: 4)
        }
        .accessibilityLabel("Nouveau pin")
        .padding(.bottom, 24)
    }
}

struct FilterPill: View {
    let title: String
    let symbol: String
    let color: Color
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .font(.subheadline.weight(.medium))
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .foregroundStyle(isSelected ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
                .background(isSelected ? AnyShapeStyle(color) : AnyShapeStyle(.regularMaterial),
                            in: Capsule())
        }
        .buttonStyle(.plain)
    }
}
