import PhotosUI
import SwiftData
import SwiftUI

/// Grande image d'un pin, avec le bouton « Image » : une bande s'ouvre en bas avec l'appareil photo,
/// les images proposées (aperçu en direct) et la coche pour valider.
struct PinImageCard: View {
    @Bindable var pin: Pin
    var height: CGFloat = 340
    /// Bouton à droite du bouton « Image » (« Le plan » sur la fiche).
    var trailingTitle: String?
    var trailingSystemImage = "arrow.triangle.2.circlepath"
    var onTrailing: (() -> Void)?

    @Environment(\.modelContext) private var context
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var isPicking = false
    /// Choix en cours (aperçu), validé par la coche.
    @State private var pending: PinImageChoice?
    @State private var showPhotoOptions = false
    @State private var showLibrary = false
    @State private var showCamera = false
    @State private var photoItem: PhotosPickerItem?

    private var shownImage: PinImage {
        pending.map { pin.image(for: $0) } ?? pin.image
    }

    var body: some View {
        // Le cadre impose la taille ; l'image (en « remplir ») s'y loge sans élargir la fiche.
        Color.clear
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .overlay { PinImageView(pin: pin, image: shownImage, small: false) }
            .clipShape(RoundedRectangle(cornerRadius: Board.radius, style: .continuous))
            .overlay(alignment: .bottom) {
                if isPicking {
                    strip
                        .padding(12)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                } else {
                    HStack {
                        imageButton
                        Spacer()
                        if let trailingTitle, let onTrailing {
                            CardActionButton(title: trailingTitle, systemImage: trailingSystemImage,
                                             action: onTrailing)
                        }
                    }
                    .padding(14)
                    .transition(.opacity)
                }
            }
            .accessibilityElement(children: .contain)
            .confirmationDialog("Photo du lieu", isPresented: $showPhotoOptions, titleVisibility: .visible) {
                if CameraPicker.isAvailable {
                    Button("Prendre une photo") { showCamera = true }
                }
                Button("Choisir dans la photothèque") { showLibrary = true }
            }
            .photosPicker(isPresented: $showLibrary, selection: $photoItem, matching: .images)
            .fullScreenCover(isPresented: $showCamera) {
                CameraPicker { image in setPhoto(image) }
                    .ignoresSafeArea()
            }
            .onChange(of: photoItem) { _, item in
                loadPhoto(from: item)
            }
    }

    // MARK: Bouton « Image »

    private var imageButton: some View {
        CardActionButton(title: "Image", systemImage: "photo") {
            pending = pin.currentChoice
            animate { isPicking = true }
        }
        .accessibilityHint("Choisir l'image de ce pin")
    }

    // MARK: Bande de choix

    private var strip: some View {
        HStack(spacing: Spacing.s) {
            Button {
                showPhotoOptions = true
            } label: {
                Image(systemName: "camera")
                    .font(.system(size: 17, weight: .regular))
                    .foregroundStyle(.ink)
                    .frame(width: 52, height: 52)
                    .background(Color.paper, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(pin.hasPhoto ? "Changer la photo" : "Ajouter une photo")

            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: Spacing.s) {
                        ForEach(pin.imageOptions, id: \.self) { option in
                            optionButton(option)
                                .id(option)
                        }
                    }
                    .padding(.vertical, 2)
                }
                .onAppear {
                    if let pending { proxy.scrollTo(pending, anchor: .center) }
                }
            }

            Button(action: apply) {
                Image(systemName: "checkmark")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 52, height: 52)
                    .background(.ink, in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Valider l'image")
        }
        .padding(8)
        .background(.white, in: Capsule())
    }

    private func optionButton(_ option: PinImageChoice) -> some View {
        let isSelected = pending == option
        return Button {
            pending = option
        } label: {
            PinImageView(pin: pin, image: pin.image(for: option), small: true)
                .frame(width: 52, height: 52)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(isSelected ? Color.ink : Color.clear, lineWidth: 3)
                }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Self.label(for: option))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    static func label(for option: PinImageChoice) -> String {
        switch option {
        case .photo: "Photo"
        case .plan: "Le plan"
        case .bird: "L'oiseau"
        case .illustration(let id): Illustrations.title(of: id)
        }
    }

    // MARK: Actions

    /// Garde le choix fait à la main ; s'il revient à l'image par défaut, l'image suit de nouveau la Pinlist.
    private func apply() {
        if let pending {
            let automatic = pin.hasPhoto ? PinImage.photo : pin.defaultImage
            pin.imageChoice = pin.image(for: pending) == automatic ? nil : pending
            try? context.save()
        }
        pending = nil
        animate { isPicking = false }
    }

    private func animate(_ change: () -> Void) {
        if reduceMotion { change() } else { withAnimation(.spring(duration: 0.35)) { change() } }
    }

    private func loadPhoto(from item: PhotosPickerItem?) {
        guard let item else { return }
        Task {
            guard let data = try? await item.loadTransferable(type: Data.self),
                  let image = UIImage(data: data) else { return }
            setPhoto(image)
        }
    }

    private func setPhoto(_ image: UIImage) {
        guard let result = PhotoProcessing.process(image) else { return }
        pin.photoData = result.full
        pin.thumbnailData = result.thumbnail
        try? context.save()
        pending = .photo
        photoItem = nil
    }
}

/// Bouton blanc posé sur une grande carte (« Image », « Le plan », « L'image »).
struct CardActionButton: View {
    let title: String
    let systemImage: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .pinFont(.bodyStrong)
                .foregroundStyle(.ink)
                .padding(.horizontal, 18)
                .frame(minHeight: Spacing.tapTarget)
                .background(.white, in: Capsule())
        }
        .buttonStyle(.plain)
    }
}
