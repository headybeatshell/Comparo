import SwiftUI

enum Tool: String, CaseIterable, Identifiable {
    case notes, comparo, chop      // order of the strip at the top; the app opens on Comparo, in the middle
    var id: String { rawValue }
    var title: String {
        switch self {
        case .comparo: return "Comparo"
        case .notes: return "Notes"
        case .chop: return "Chop"
        }
    }
}

enum NotesSection { case projects, ideas, tuner }

@MainActor
final class AppState: ObservableObject {
    /// One instance, so the "Enregistrer une idée" shortcut can reach it.
    static let shared = AppState()

    @Published var tool: Tool = .comparo
    @Published var notesSection: NotesSection = .projects
    /// Set by the shortcut; Notes starts a recording and clears it.
    @Published var quickRecord = false

    func requestQuickRecord() {
        tool = .notes
        quickRecord = true
    }
}

/// Logo + tool name at the top of every tool. The three tools sit side by side on a strip:
/// swipe it sideways (or tap the next name, peeking at the edge) to change tool.
struct AppHeader: View {
    @EnvironmentObject private var app: AppState
    @State private var drag: CGFloat = 0
    @State private var width: CGFloat = 390
    private let itemW: CGFloat = 160
    private let tools = Tool.allCases

    private var index: Int { tools.firstIndex(of: app.tool) ?? 0 }

    var body: some View {
        // The strip sits in an overlay so it never widens the page
        Color.clear
            .frame(maxWidth: .infinity)
            .frame(height: 48)
            .overlay(alignment: .leading) { strip }
            .clipped()
            // The neighbours fade out at the edges, and before the "?" button
            .mask(LinearGradient(stops: [
                .init(color: .clear, location: 0),
                .init(color: .black, location: 0.10),
                .init(color: .black, location: 0.82),
                .init(color: .clear, location: 0.93),
            ], startPoint: .leading, endPoint: .trailing))
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .modifier(SidewaysPan(enabled: true,
                changed: { dx in
                    var t = Transaction(); t.disablesAnimations = true
                    let atEnd = (dx > 0 && index == 0) || (dx < 0 && index == tools.count - 1)
                    withTransaction(t) { drag = atEnd ? dx * 0.25 : dx }
                },
                ended: { dx, vx in
                    if (dx < -50 || vx < -400) && index < tools.count - 1 { go(to: index + 1) }
                    else if (dx > 50 || vx > 400) && index > 0 { go(to: index - 1) }
                    else { withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { drag = 0 } }
                }))
            .overlay(alignment: .trailing) { HelpButton().offset(x: 8) }
            .sensoryFeedback(.selection, trigger: app.tool)
    }

    private var strip: some View {
        HStack(spacing: 0) {
            ForEach(Array(tools.enumerated()), id: \.element) { k, t in
                item(t)
                    .frame(width: itemW, height: 48)
                    .opacity(k == index ? 1 : 0.55)
                    .contentShape(Rectangle())
                    .onTapGesture { if k != index { go(to: k) } }
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(k == index ? [.isHeader, .isSelected] : .isButton)
                    .accessibilityAction { if k != index { go(to: k) } }
            }
        }
        .fixedSize()
        .offset(x: width / 2 - itemW / 2 - CGFloat(index) * itemW + drag)
    }

    private func item(_ t: Tool) -> some View {
        HStack(spacing: 12) {
            switch t {
            case .comparo: ComparoLogo()
            case .notes: NotesLogo()
            case .chop: ChopLogo()
            }
            Text(t.title.uppercased()).font(.display(20, .medium)).lineLimit(1).fixedSize()
        }
    }

    /// Slides the strip to the tool, then opens it.
    private func go(to k: Int) {
        withAnimation(.easeOut(duration: 0.22)) { drag = CGFloat(index - k) * itemW } completion: {
            var t = Transaction(); t.disablesAnimations = true
            withTransaction(t) { drag = 0; app.tool = tools[k] }
        }
    }
}

/// Cream square with three black lines (Notes).
struct NotesLogo: View {
    var body: some View {
        ZStack {
            Rectangle().fill(Color.acInk)
            VStack(spacing: 2.75) {
                ForEach(0..<3, id: \.self) { _ in Rectangle().fill(Color.acBackground).frame(width: 16, height: 2.5) }
            }
        }
        .frame(width: 30, height: 30)
        .accessibilityHidden(true)
    }
}

/// Outlined capsule; solid white when selected (tool switch, filters, stages).
struct PillButton: View {
    let title: String
    var selected = false
    var height: CGFloat = 34
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            MonoLabel(text: title, size: 11.5, tracking: 0.16)
                .foregroundStyle(selected ? Color.black : Color.acMuted)
                .padding(.horizontal, 16)
                .frame(height: height)
                .background(selected ? Color.white : Color.clear, in: Capsule())
                .overlay(Capsule().strokeBorder(selected ? Color.white : Color.acLine, lineWidth: 1.5))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// Action capsule: mint when primary, outlined otherwise; coral outline when armed for deletion.
struct ActionPill: View {
    let title: String
    var primary = false
    var danger = false
    var armed = false
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            MonoLabel(text: title, size: 12, tracking: 0.14)
                .lineLimit(1)
                .foregroundStyle(primary ? Color.acMintInk : armed ? Color.acCoralHi : danger ? Color.acMuted : Color.acInk)
                .padding(.horizontal, 16).padding(.vertical, 10)
                .background(primary ? Color.acMint : Color.clear, in: Capsule())
                .overlay(Capsule().strokeBorder(primary ? Color.acMint : armed ? Color.acCoral : Color.acLine, lineWidth: 1))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

/// Heart on a row: coral when it is a favourite.
struct HeartButton: View {
    let on: Bool
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: on ? "heart.fill" : "heart")
                .font(.system(size: 19))
                .foregroundStyle(on ? Color.acCoral : Color.acMuted)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressScale())
        .accessibilityLabel(on ? L("Retirer des favoris") : L("Ajouter aux favoris"))
    }
}

/// Round heart filter: white when only favourites are shown.
struct HeartFilter: View {
    let on: Bool
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: on ? "heart.fill" : "heart")
                .font(.system(size: 17, weight: .regular))
                .foregroundStyle(on ? Color.black : Color.acInk)
                .frame(width: 40, height: 40)
                .background(Circle().fill(on ? Color.white : .clear))
                .overlay(Circle().strokeBorder(on ? Color.white : Color.acLine, lineWidth: 1.5))
                .contentShape(Circle())
        }
        .buttonStyle(PressScale())
        .accessibilityLabel(L("Afficher seulement les favoris"))
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// Small "turn the iPhone" button, on the screens that can go landscape (iPhone only).
struct RotateButton: View {
    var toLandscape = true
    var body: some View {
        if Orientation.isPhone {
            Button { Orientation.turn(toLandscape: toLandscape) } label: {
                Image(systemName: toLandscape ? "rectangle.landscape.rotate" : "rectangle.portrait.rotate")
                    .font(.system(size: 16, weight: .regular))
                    .foregroundStyle(Color.acInk)
                    .frame(width: 40, height: 40)
                    .overlay(Circle().strokeBorder(Color.acLine, lineWidth: 1.5))
                    .contentShape(Circle())
            }
            .buttonStyle(PressScale())
            .accessibilityLabel(toLandscape ? L("Passer en plein écran") : L("Revenir en portrait"))
            .accessibilityHint(toLandscape ? L("Vous pouvez aussi tourner l’iPhone") : "")
        }
    }
}

/// Round mint "+" button (new project, new version).
struct PlusButton: View {
    let label: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: "plus")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(Color.acMintInk)
                .frame(width: 40, height: 40)
                .background(Color.acMint, in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(PressScale())
        .accessibilityLabel(label)
    }
}

/// Small yellow "!" that shows a message when touched.
struct WarnBadge: View {
    let message: String
    @State private var shown = false
    var body: some View {
        Button { shown = true } label: {
            Text("!")
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(Color.black)
                .frame(width: 24, height: 24)
                .background(Color.acWarn, in: Circle())
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(L("Avertissement"))
        .accessibilityHint(message)
        .popover(isPresented: $shown) {
            Text(message)
                .font(.text(15))
                .foregroundStyle(Color.acInk)
                .frame(width: 250, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 24).padding(.vertical, 22)
                .presentationCompactAdaptation(.popover)
                .presentationBackground(Color.acChip)
        }
    }
}

/// Wraps its children onto several lines.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, line: CGFloat = 0, maxX: CGFloat = 0
        for v in subviews {
            let s = fit(v, width)
            if x > 0 && x + s.width > width { x = 0; y += line + spacing; line = 0 }
            x += s.width + spacing
            maxX = max(maxX, x - spacing)
            line = max(line, s.height)
        }
        return CGSize(width: min(maxX, width), height: y + line)
    }

    /// Natural size, but never wider than the container (long labels truncate or wrap instead of overflowing).
    private func fit(_ v: LayoutSubview, _ width: CGFloat) -> CGSize {
        let ideal = v.sizeThatFits(.unspecified)
        guard width.isFinite, ideal.width > width else { return ideal }
        return v.sizeThatFits(ProposedViewSize(width: width, height: nil))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, line: CGFloat = 0
        for v in subviews {
            let s = fit(v, bounds.width)
            if x > bounds.minX && x + s.width > bounds.maxX { x = bounds.minX; y += line + spacing; line = 0 }
            v.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(s))
            x += s.width + spacing
            line = max(line, s.height)
        }
    }
}

/// Big light section title ("Écouter sur", "Projets", "Versions"…).
struct SectionTitle: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text)
            .font(.display(48))
            .tracking(-1.5)
            .accessibilityAddTraits(.isHeader)
    }
}

/// Root: the current tool. Switching tools pauses the other one.
struct RootView: View {
    @EnvironmentObject private var app: AppState
    @EnvironmentObject private var comparo: ComparoModel
    @EnvironmentObject private var notesPlayer: NotesPlayer
    @EnvironmentObject private var chop: ChopModel
    @EnvironmentObject private var ideas: IdeasStore
    @EnvironmentObject private var recorder: IdeaRecorder
    @EnvironmentObject private var notes: NotesStore
    @EnvironmentObject private var pro: ProStore
    @Environment(\.verticalSizeClass) private var vClass

    /// The screens that may turn: a Notes version's timeline, Chop's "Découper".
    private var rotatable: Bool {
        switch app.tool {
        case .notes: return notes.currentBounce != nil
        case .chop: return chop.current != nil && chop.mode == .cut
        case .comparo: return false
        }
    }
    /// iPhone held sideways on one of those screens: the waveform fills the screen.
    private var landscape: Bool { Orientation.isPhone && vClass == .compact && rotatable }

    var body: some View {
        ZStack {
            Group {
                switch app.tool {
                case .comparo: ComparoView()
                case .notes: NotesView()
                case .chop: ChopView()
                }
            }
            .opacity(landscape ? 0 : 1)
            .allowsHitTesting(!landscape)
            .accessibilityHidden(landscape)

            if landscape {
                Group {
                    if app.tool == .notes { NotesLandscape() } else { ChopLandscape() }
                }
                .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.2), value: landscape)
        .onChange(of: rotatable, initial: true) { _, on in Orientation.allowLandscape(on) }
        .onChange(of: landscape) { _, _ in Orientation.endEditing() }
        .onChange(of: app.tool) { _, t in
            if t != .comparo { comparo.pause() }
            if t != .notes { notesPlayer.pause(); recorder.stop() }   // leaving Notes ends the take (it is kept)
            if t != .chop { chop.stop() }
        }
        .onAppear {
            let store = ideas
            recorder.onFinish = { take in Task { await store.add(take) } }
        }
        // Without Pro: no click or count-in, and Comparo plays the files as they are
        .onChange(of: pro.isPro, initial: true) { _, on in
            recorder.proUnlocked = on
            if !on {
                if comparo.sim != .off { comparo.setSim(.off) }
                if comparo.norm != .off { comparo.setNorm(.off) }
            }
        }
        .fullScreenCover(item: $pro.offer) { feature in
            ProSheet(feature: feature) { pro.offer = nil }
                .environmentObject(pro)
        }
    }
}
