import SwiftUI
import UniformTypeIdentifiers

struct ComparoView: View {
    @EnvironmentObject private var model: ComparoModel
    @EnvironmentObject private var pro: ProStore
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var picking: Side?
    @State private var swipedSlot: String?
    @State private var showPicker = false
    @State private var scrubValue: Double = 0

    private var compact: Bool { sizeClass == .compact }

    var body: some View {
        ScrollView {
            VStack(spacing: 44) {
                AppHeader()
                // Tighter here, so the playhead fits on the first screen of an iPhone
                VStack(spacing: 28) {
                    slots
                    transport
                }
                simulator
                normalization
            }
            .padding(.horizontal, 16)
            .padding(.top, 24).padding(.bottom, 48)
            .frame(maxWidth: 720)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        // Black strip behind the status bar, so scrolled content does not show under the clock
        .safeAreaInset(edge: .top, spacing: 0) { Color.clear.frame(height: 0).background(Color.acBackground) }
        .background(Color.acBackground.ignoresSafeArea())
        .foregroundStyle(Color.acInk)
        .fileImporter(isPresented: $showPicker, allowedContentTypes: [.audio], allowsMultipleSelection: true) { result in
            guard case .success(let urls) = result, !urls.isEmpty else { return }
            if urls.count >= 2 {
                model.load(.A, urls[0]); model.load(.B, urls[1])
            } else if let side = picking {
                model.load(side, urls[0])
            } else {
                model.loadNext(urls[0])
            }
        }
    }

    private func pick(_ side: Side?) { picking = side; showPicker = true }

    // MARK: - Sections

    @ViewBuilder private var slots: some View {
        let layout = compact ? AnyLayout(VStackLayout(spacing: 14)) : AnyLayout(HStackLayout(alignment: .top, spacing: 14))
        layout {
            ForEach([Side.A, .B], id: \.self) { side in
                SwipeToDelete(id: side.rawValue, open: $swipedSlot, title: L("Retirer"), corner: 24,
                              enabled: model.slot(side).loaded) {
                    withAnimation(.easeOut(duration: 0.25)) { swipedSlot = nil; model.clear(side) }
                } content: {
                    SlotCard(side: side, slot: model.slot(side), active: model.active == side, norm: model.norm,
                             normGain: model.normGain(side), compact: compact) { pick(side) }
                }
            }
        }
    }

    private var transport: some View {
        VStack(spacing: 16) {
            HStack(spacing: 14) {
                ForEach(Side.allCases) { side in
                    let on = model.active == side
                    let enabled = model.slot(side).loaded
                    Button { model.setActive(side) } label: {
                        MonoLabel(text: side.rawValue, size: 15, tracking: 0.2)
                            .frame(maxWidth: compact ? .infinity : nil)
                            .frame(minWidth: 128, minHeight: 56)
                            .foregroundStyle(on ? Color.black : (enabled ? Color.acInk : Color.acMuted))
                            .background(on ? Color.white : Color.clear, in: Capsule())
                            .overlay(Capsule().strokeBorder(on ? Color.white : Color.acLine, lineWidth: 1.5))
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .disabled(!enabled)
                    .opacity(enabled ? 1 : 0.35)
                    .keyboardShortcut(KeyEquivalent(Character(side.rawValue.lowercased())), modifiers: [])
                    .accessibilityLabel(L("Écouter \(side.rawValue)"))
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            .frame(maxWidth: compact ? .infinity : nil)

            // Play stays centred; the warning sits on its left, the loop icon on its right
            HStack(spacing: 0) {
                Color.clear.frame(maxWidth: .infinity)
                    .overlay { if model.anyLoaded && !model.warning.isEmpty { WarnBadge(message: model.warning) } }
                PlayDisc(playing: model.playing, enabled: model.anyLoaded, size: compact ? 152 : 200) {
                    model.togglePlay()
                }
                .keyboardShortcut(.space, modifiers: [])
                Color.clear.frame(maxWidth: .infinity)
                    .overlay {
                        // Only once a file is in A or B
                        if model.anyLoaded {
                        Button { model.loop.toggle() } label: {
                            Image(systemName: "repeat")
                                .font(.system(size: 20, weight: .medium))
                                .foregroundStyle(model.loop ? Color.white : Color.acMuted)
                                .frame(width: 44, height: 44)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(PressScale())
                        .accessibilityLabel(L("Boucle"))
                        .accessibilityAddTraits(model.loop ? .isSelected : [])
                        .transition(.opacity)
                        }
                    }
                    .animation(.easeOut(duration: 0.2), value: model.anyLoaded)
            }

            MonoLabel(text: "\(Format.time(model.scrubbing ? scrubValue : model.position)) / \(Format.time(model.duration))")
                .foregroundStyle(Color.acMuted)
                .monospacedDigit()

            Slider(value: Binding(
                get: { model.scrubbing ? scrubValue : model.position },
                set: { scrubValue = $0 }),
                   in: 0...max(model.duration, 0.01),
                   onEditingChanged: { editing in
                if editing { scrubValue = model.position; model.scrubbing = true }
                else { model.seek(to: scrubValue); model.scrubbing = false }
            })
            .tint(Color.acInk)
            .disabled(!model.anyLoaded)
            .accessibilityLabel(L("Position"))

        }
    }

    private var simulator: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 12) {
                SectionTitle(L("Écouter sur"))
                ProBadge()
            }
            .padding(.bottom, 8)
            ForEach(SimMode.allCases) { mode in
                OptionRow(label: mode.label, selected: model.sim == mode, action: {
                    if mode == .off || pro.require(.listen) { model.setSim(mode) }
                }) {
                    Circle().fill(model.sim == mode ? Color.acMint : .clear).frame(width: 10, height: 10)
                }
            }
            if let note = model.sim.preset?.note {
                Text(note).font(.text(16)).foregroundStyle(Color.acMuted).padding(.top, 16)
            }
        }
    }

    private var normalization: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 12) {
                SectionTitle(L("Normalisation"))
                ProBadge()
            }
            .padding(.bottom, 8)
            ForEach(NormMode.allCases) { mode in
                let on = model.norm == mode
                OptionRow(label: mode.label, selected: on, action: {
                    if mode == .off || pro.require(.listen) { model.setNorm(mode) }
                }) {
                    MonoLabel(text: mode.chip, size: 12, tracking: 0.14)
                        .foregroundStyle(on ? Color.acMintInk : Color.acMuted)
                        .padding(.horizontal, 12).padding(.vertical, 7)
                        .background(on ? Color.acMint : Color.acChip, in: RoundedRectangle(cornerRadius: 10))
                        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(on ? Color.acMint : Color.acLine))
                }
            }
            let txt = model.comparisonText
            if !txt.isEmpty {
                Text(LocalizedStringKey(txt))
                    .font(.text(16)).foregroundStyle(Color.acMuted).tint(Color.acInk)
                    .padding(.top, 16)
            }
        }
    }

}

/// One track: dark card, or cream card when it is the one you hear.
private struct SlotCard: View {
    let side: Side
    let slot: TrackSlot
    let active: Bool
    let norm: NormMode
    let normGain: Double
    let compact: Bool
    let pick: () -> Void

    private var on: Bool { active && slot.loaded }
    private var muted: Color { on ? .acCardMuted : .acMuted }

    var body: some View {
        Button(action: pick) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top) {
                    MonoLabel(text: L("Piste \(side.rawValue)")).foregroundStyle(muted)
                    Spacer()
                    if slot.loaded {
                        MonoLabel(text: L("Changer"), size: 11, tracking: 0.14)
                            .padding(.horizontal, 12).padding(.vertical, 5)
                            .overlay(Capsule().strokeBorder(lineWidth: 1))
                            .opacity(0.7)
                    }
                }
                Text(slot.name ?? L("Choisir un fichier"))
                    .font(.display(24, .regular))
                    .foregroundStyle(slot.loaded || slot.loading ? (on ? Color.acCardInk : Color.acInk) : Color.acMuted)
                    .lineLimit(3)
                    .multilineTextAlignment(.leading)
                MonoLabel(text: meta, size: 11.5, tracking: 0.12).foregroundStyle(muted)
                Spacer(minLength: 0)
                loudness
            }
            .frame(maxWidth: .infinity, minHeight: compact ? 0 : 210, alignment: .topLeading)
            .padding(.horizontal, 20).padding(.top, 20).padding(.bottom, 22)
            .foregroundStyle(on ? Color.acCardInk : Color.acInk)
            .background(on ? Color.acCard : Color.acChip, in: RoundedRectangle(cornerRadius: 24))
            .overlay(RoundedRectangle(cornerRadius: 24).strokeBorder(on ? Color.acCard : Color.acLine))
            .contentShape(RoundedRectangle(cornerRadius: 24))
            .animation(.easeOut(duration: 0.2), value: on)
        }
        .buttonStyle(PressScale())
        .accessibilityLabel(L("Piste \(side.rawValue), \(slot.name ?? L("vide"))"))
        .accessibilityHint(L("Choisir un fichier"))
    }

    private var meta: String {
        if slot.loading { return L("Chargement…") }
        if let e = slot.error { return e }
        if let a = slot.audio { return a.info.summary }
        return ""
    }

    @ViewBuilder private var loudness: some View {
        if slot.loaded {
            if let m = slot.meter {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(Format.db(m.lufs)).font(.display(38, .medium)).tracking(-1).monospacedDigit()
                        MonoLabel(text: "LUFS", size: 12, tracking: 0.14).foregroundStyle(muted)
                    }
                    HStack(spacing: 0) {
                        MonoLabel(text: "True peak \(Format.db(m.truePeak)) dBTP", size: 11.5, tracking: 0.1)
                            .foregroundStyle(m.truePeak > -1 ? (on ? Color.acWarnOnCard : Color.acWarn) : muted)
                        if norm != .off {
                            MonoLabel(text: " · \(norm.label) \(Format.db(normGain, signed: true)) dB", size: 11.5, tracking: 0.1)
                        }
                    }
                    .lineLimit(2)
                    .accessibilityHint(m.truePeak > -1 ? L("Crête au-dessus de −1 dBTP : risque de saturation après encodage") : "")
                }
            } else if slot.measuring {
                MonoLabel(text: L("Mesure du volume…"), size: 11.5, tracking: 0.1).foregroundStyle(muted)
            }
        }
    }
}
