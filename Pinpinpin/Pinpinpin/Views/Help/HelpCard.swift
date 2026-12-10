import SwiftUI

/// Les visuels des pages d'aide, composés avec les éléments de l'app (illustrations, pastilles,
/// plan teinté, avatars, feuille « Ajouter à Pinpin »). Dessinés pour 342 × 420 pt, mis à l'échelle.
/// Les lieux et prénoms sont des exemples.
struct HelpCard: View {
    let visual: HelpPage.Visual
    let colorHex: String

    var body: some View {
        GeometryReader { proxy in
            let scale = min(proxy.size.width / 342, proxy.size.height / 420)
            ZStack {
                Color(hex: colorHex)
                Group {
                    switch visual {
                    case .lockScreen: LockScreenVisual()
                    case .pinlists: PinlistsVisual()
                    case .nearby: NearbyVisual()
                    case .share: ShareVisual()
                    }
                }
                .frame(width: 342, height: 420)
                .scaleEffect(scale)
                .frame(width: proxy.size.width, height: proxy.size.height)
            }
        }
    }
}

// MARK: - 1. Écran verrouillé

private struct LockScreenVisual: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pulsing = false

    var body: some View {
        ZStack(alignment: .topLeading) {
            LinearGradient(colors: [Color.pinBlue, Color.lilac], startPoint: .top, endPoint: .bottom)
            // Le paysage d'une illustration en fond d'écran.
            Image("illu-nature-parc")
                .resizable()
                .scaledToFill()
                .frame(width: 342, height: 250)
                .clipped()
                .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.35)],
                                     startPoint: .top, endPoint: .bottom))
                .offset(y: 170)

            VStack(spacing: 0) {
                Text(Date.now.formatted(.dateTime.weekday(.wide).day().month(.wide)))
                    .font(.system(size: 17, weight: .semibold))
                Text(Date.now.formatted(date: .omitted, time: .shortened))
                    .font(.system(size: 74, weight: .semibold))
                    .tracking(-2)
            }
            .foregroundStyle(.white)
            .frame(width: 342)
            .padding(.top, 30)

            ZStack {
                Circle()
                    .stroke(Color.pinYellow.opacity(0.6), lineWidth: 6)
                    .frame(width: 64, height: 64)
                    .scaleEffect(pulsing ? 1.45 : 1)
                    .opacity(pulsing ? 0 : 1)
                    .opacity(reduceMotion ? 0 : 1)
                Circle()
                    .fill(Color.pinYellow)
                    .frame(width: 64, height: 64)
                BrandPinMark(width: 36)
                    .foregroundStyle(Color.ink)
                    .offset(x: 2)
            }
            .offset(x: 30, y: 420 - 30 - 64)

            Text("Un toucher, c'est pinné")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.ink)
                .padding(.horizontal, 14)
                .frame(height: 36)
                .background(.white, in: Capsule())
                .offset(x: 108, y: 420 - 44 - 36)
        }
        .frame(width: 342, height: 420, alignment: .topLeading)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeOut(duration: 1.8).repeatForever(autoreverses: false)) { pulsing = true }
        }
    }
}

// MARK: - 2. Pinlists

private struct PinlistsVisual: View {
    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                MiniPinCard(image: "illu-restos-restaurant", name: "Chez Lucette", dot: "#EE5E37")
                    .rotationEffect(.degrees(-9))
                    .offset(x: -88, y: 22)
                MiniPinCard(image: "illu-nature-parc", name: "Parc Robinson", dot: "#DFF37D")
                    .rotationEffect(.degrees(8))
                    .offset(x: 88, y: 22)
                MiniPinCard(image: "illu-bars-cocktails", name: "Le Comptoir bleu", dot: "#D9B8F3")
                    .offset(y: -6)
            }
            .frame(height: 280)
            .padding(.top, 36)

            HStack(spacing: 10) {
                HStack(spacing: 8) {
                    Circle().fill(Color.pinOrange).frame(width: 12, height: 12)
                    Text("Restos").font(.system(size: 15, weight: .semibold))
                }
                .foregroundStyle(.ink)
                .padding(.horizontal, 18)
                .frame(height: 40)
                .background(.white, in: Capsule())
                HStack(spacing: 8) {
                    Text("3").font(.system(size: 18, weight: .semibold)).foregroundStyle(.pinYellow)
                    Text("à trier").font(.system(size: 15, weight: .semibold)).foregroundStyle(.white)
                }
                .padding(.horizontal, 16)
                .frame(height: 40)
                .background(Color.ink, in: Capsule())
            }
            .padding(.top, 34)
            Spacer(minLength: 0)
        }
        .frame(width: 342, height: 420)
    }
}

/// Une carte de pin du board, en petit : l'illustration et sa pastille.
private struct MiniPinCard: View {
    let image: String
    let name: LocalizedStringKey
    let dot: String

    var body: some View {
        Image(image)
            .resizable()
            .scaledToFill()
            .frame(width: 142, height: 178)
            .clipped()
            .overlay(alignment: .bottomLeading) {
                HStack(spacing: 6) {
                    Circle().fill(Color(hex: dot)).frame(width: 8, height: 8)
                    Text(name).pinFont(.pill).foregroundStyle(.ink).lineLimit(1)
                }
                .padding(.horizontal, 10)
                .frame(height: 26)
                .background(.white, in: Capsule())
                .padding(8)
            }
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .shadow(color: .black.opacity(0.12), radius: 14, y: 8)
    }
}

// MARK: - 3. Près de moi et rappels

private struct NearbyVisual: View {
    var body: some View {
        ZStack(alignment: .topLeading) {
            StylizedPlan(colorHex: "#DFF37D", seed: 7, focus: UnitPoint(x: 0.48, y: 0.38), fadesBottom: false)
            // Ma position.
            Circle().fill(Color.pinBlue.opacity(0.18)).frame(width: 56, height: 56)
                .offset(x: 158 - 28, y: 156 - 28)
            Circle().fill(Color.pinBlue).frame(width: 18, height: 18)
                .overlay(Circle().strokeBorder(.white, lineWidth: 3))
                .offset(x: 158 - 9, y: 156 - 9)
            PinTileArt(image: "illu-restos-cafe").offset(x: 56, y: 66)
            PinTileArt(image: "illu-restos-restaurant").offset(x: 210, y: 80)

            // La notification de rappel.
            HStack(spacing: 12) {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(Color.paper)
                    .frame(width: 34, height: 34)
                    .overlay { TwoToneMark(circle: .pinGreen, wedge: .pinYellow, width: 22) }
                VStack(alignment: .leading, spacing: 2) {
                    Text("Chez Lucette est à 150 m")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.ink)
                    Text("Dans ta Pinlist Restos")
                        .font(.system(size: 12))
                        .foregroundStyle(.muted)
                }
                Spacer(minLength: 0)
                Image("illu-restos-restaurant-small")
                    .resizable().scaledToFill()
                    .frame(width: 40, height: 40)
                    .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
            }
            .padding(12)
            .frame(width: 310)
            .background(.white, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .shadow(color: .black.opacity(0.08), radius: 12, y: 4)
            .offset(x: 16, y: 320)
        }
        .frame(width: 342, height: 420, alignment: .topLeading)
    }
}

/// Un pin sur la carte : son illustration, en carré blanc.
private struct PinTileArt: View {
    let image: String

    var body: some View {
        Image("\(image)-small")
            .resizable().scaledToFill()
            .frame(width: 42, height: 42)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .padding(3)
            .background(.white, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
            .shadow(color: .black.opacity(0.12), radius: 6, y: 3)
    }
}

// MARK: - 4. Ajouter et partager

private struct ShareVisual: View {
    private let members = [
        PinlistMember(id: "l", name: "Léa", isOwner: true, order: 0),
        PinlistMember(id: "s", name: "Sam", isOwner: false, order: 1),
        PinlistMember(id: "i", name: "Inès", isOwner: false, order: 3),
    ]

    var body: some View {
        ZStack(alignment: .topLeading) {
            HStack(spacing: 12) {
                HStack(spacing: -12) {
                    MemberAvatar(member: nil, size: 44)
                    ForEach(members) { MemberAvatar(member: $0, size: 44) }
                }
                VStack(alignment: .leading, spacing: 0) {
                    Text("Lisbonne").font(.system(size: 15, weight: .semibold))
                    Text("4 membres").font(.system(size: 15))
                }
                .foregroundStyle(.inkDeep)
            }
            .offset(x: 20, y: 22)

            // La feuille « Ajouter à Pinpin », en petit.
            VStack(alignment: .leading, spacing: 14) {
                Text("Ajouter à Pinpin")
                    .font(.system(size: 21, weight: .medium))
                    .tracking(-0.4)
                    .foregroundStyle(.ink)
                HStack(spacing: 12) {
                    Image("illu-restos-glacier-small")
                        .resizable().scaledToFill()
                        .frame(width: 72, height: 72)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Lieu trouvé dans le post")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.pinGreen)
                        Text("La Petite Fabrique")
                            .font(.system(size: 17, weight: .medium))
                            .foregroundStyle(.ink)
                        Text("Asnières · 650 m")
                            .font(.system(size: 13))
                            .foregroundStyle(.muted)
                    }
                    Spacer(minLength: 0)
                }
                .padding(10)
                .background(.white, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                HStack(spacing: 10) {
                    PinGlyph(size: 16)
                    Text("Épingler").font(.system(size: 17, weight: .semibold))
                }
                .foregroundStyle(.ink)
                .frame(maxWidth: .infinity, minHeight: 52)
                .background(Color.pinYellow, in: Capsule())
                Spacer(minLength: 0)
            }
            .padding(20)
            .frame(width: 294, height: 300, alignment: .topLeading)
            .background(Color.paper, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
            .shadow(color: .black.opacity(0.12), radius: 18, y: 6)
            .offset(x: 24, y: 144)
        }
        .frame(width: 342, height: 420, alignment: .topLeading)
    }
}
