import SwiftData
import SwiftUI

/// « À trier » : une pile de cartes. Toucher une Pinlist range la carte du dessus ;
/// « Plus tard » la passe sous la pile, sans la perdre.
struct SortView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @EnvironmentObject private var navigation: AppNavigation
    @Query(sort: \PinCategory.name) private var categories: [PinCategory]
    @Query(filter: #Predicate<Pin> { $0.category == nil }, sort: \Pin.createdAt, order: .reverse)
    private var toSort: [Pin]

    /// Ordre de la pile (identifiants), fixé à l'ouverture puis modifié par « Plus tard ».
    @State private var order: [UUID] = []
    /// Carte qui part vers une Pinlist (animation).
    @State private var leaving: UUID?
    @State private var filed = 0

    private var orderedLists: [PinCategory] {
        // Une Pinlist rejointe où seul le créateur ajoute des pins n'est pas proposée.
        let created = categories.filter { $0.originKey == nil && $0.canAddPins }
        let originals = categories
            .filter { $0.originKey != nil }
            .sorted { (DefaultCategories.order(of: $0.originKey) ?? 0) < (DefaultCategories.order(of: $1.originKey) ?? 0) }
        return originals + created
    }

    /// La pile : l'ordre choisi, puis les pins arrivés entre-temps.
    private var stack: [Pin] {
        let byID = Dictionary(toSort.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let known = order.compactMap { byID[$0] }
        let newcomers = toSort.filter { !order.contains($0.id) }
        return newcomers + known
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("À trier")
                    .pinFont(.boardTitle)
                    .foregroundStyle(.ink)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                RoundButton(systemImage: "xmark", size: 50, accessibilityLabel: "Fermer") {
                    dismiss()
                }
            }
            .padding(.horizontal, Board.margin)
            .padding(.top, Spacing.s)

            if stack.isEmpty {
                emptyState
            } else {
                cardStack
                    .padding(.top, Spacing.xl)
                    .padding(.horizontal, 36)
                pinlistButtons
                    .padding(.top, Spacing.xl)
                    .padding(.horizontal, Board.margin)
                Spacer(minLength: Spacing.l)
                Button("Plus tard", action: later)
                    .pinFont(.boardBody)
                    .foregroundStyle(.muted)
                    .frame(maxWidth: .infinity, minHeight: Spacing.tapTarget)
                    .padding(.bottom, Spacing.s)
                    .accessibilityHint("Passe cette carte sous la pile")
            }
        }
        .background(.paper)
        .toolbar(.hidden, for: .navigationBar)
        .sensoryFeedback(.success, trigger: filed)
        .onAppear {
            navigation.hideTabBar()
            if order.isEmpty { order = toSort.map(\.id) }
        }
        .onDisappear { navigation.showTabBar() }
    }

    // MARK: Pile

    private var cardStack: some View {
        let shown = Array(stack.prefix(3))
        return ZStack {
            ForEach(Array(shown.enumerated().reversed()), id: \.element.id) { index, pin in
                SortCard(pin: pin)
                    .rotationEffect(.degrees(index == 0 ? 0 : (index == 1 ? -2.5 : 2.5)))
                    .offset(y: CGFloat(index) * 10)
                    .scaleEffect(1 - CGFloat(index) * 0.03, anchor: .bottom)
                    .modifier(LeavingCard(isLeaving: leaving == pin.id, reduceMotion: reduceMotion))
                    .accessibilityHidden(index != 0)
                    .zIndex(Double(-index))
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 400)
    }

    private var pinlistButtons: some View {
        FlowLayout(spacing: 10) {
            ForEach(orderedLists) { category in
                Button {
                    file(into: category)
                } label: {
                    Text(category.name)
                        .pinFont(.bodyStrong)
                        .foregroundStyle(PinlistPalette.foreground(on: category.colorHex))
                        .lineLimit(1)
                        .padding(.horizontal, 26)
                        .frame(minWidth: 108, minHeight: 64)
                        .background(Color(hex: category.colorHex), in: Capsule())
                }
                .buttonStyle(BoardCardButtonStyle())
                .accessibilityLabel("Ranger dans \(category.name)")
                .disabled(leaving != nil)
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: Spacing.l) {
            Spacer()
            TwoToneMark(circle: .pinGreen, wedge: .pinYellow, width: 72)
            Text("Tout est rangé.")
                .pinFont(.cardName)
                .foregroundStyle(.ink)
            Text("Les pins posés sans Pinlist arriveront ici.")
                .pinFont(.boardBody)
                .foregroundStyle(.muted)
                .multilineTextAlignment(.center)
            Spacer()
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, Board.margin)
    }

    // MARK: Actions

    private func file(into category: PinCategory) {
        guard let top = stack.first, leaving == nil else { return }
        let id = top.id
        let finish = {
            top.category = category
            try? context.save()
            order.removeAll { $0 == id }
            leaving = nil
            filed += 1
        }
        if reduceMotion {
            withAnimation(.easeOut(duration: 0.2)) { leaving = id }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { withAnimation { finish() } }
        } else {
            withAnimation(.easeIn(duration: 0.3)) { leaving = id }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                withAnimation(.spring(duration: 0.4)) { finish() }
            }
        }
    }

    /// La carte du dessus passe sous la pile.
    private func later() {
        guard let top = stack.first, stack.count > 1 else { return }
        var ids = stack.map(\.id)
        ids.removeFirst()
        ids.append(top.id)
        if reduceMotion {
            order = ids
        } else {
            withAnimation(.spring(duration: 0.45, bounce: 0.1)) { order = ids }
        }
    }
}

/// La carte qui part vers sa Pinlist : elle descend et s'efface (fondu seul sans animation).
private struct LeavingCard: ViewModifier {
    let isLeaving: Bool
    let reduceMotion: Bool

    func body(content: Content) -> some View {
        content
            .offset(y: isLeaving && !reduceMotion ? 260 : 0)
            .scaleEffect(isLeaving && !reduceMotion ? 0.6 : 1)
            .opacity(isLeaving ? 0 : 1)
    }
}

/// Une carte de la pile : le plan, le nom et l'heure du pin.
struct SortCard: View {
    let pin: Pin

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Color.clear
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .overlay { PinImageView(pin: pin, image: pin.image, small: false) }
                .clipped()
                .overlay(alignment: .bottom) {
                    LinearGradient(colors: [.white.opacity(0), .white], startPoint: .top, endPoint: .bottom)
                        .frame(height: 90)
                }
            VStack(alignment: .leading, spacing: 6) {
                Text(pin.displayTitle)
                    .pinFont(.cardName)
                    .foregroundStyle(.ink)
                    .lineLimit(2)
                Text(Self.whenText(pin.createdAt))
                    .pinFont(.secondary)
                    .foregroundStyle(.ink)
            }
            .padding(.horizontal, 26)
            .padding(.bottom, 26)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.white)
        }
        .background(.white)
        .clipShape(RoundedRectangle(cornerRadius: Board.radius, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    /// « Aujourd'hui à 18:22 », « Hier à 9:05 », « 3 déc. à 12:40 ».
    static func whenText(_ date: Date) -> String {
        let time = date.formatted(date: .omitted, time: .shortened)
        let calendar = Calendar.current
        if calendar.isDateInToday(date) { return "Aujourd'hui à \(time)" }
        if calendar.isDateInYesterday(date) { return "Hier à \(time)" }
        return "\(date.formatted(.dateTime.day().month(.abbreviated))) à \(time)"
    }
}
