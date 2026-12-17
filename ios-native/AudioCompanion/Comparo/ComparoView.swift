import SwiftUI
import UniformTypeIdentifiers

struct ComparoView: View {
    @EnvironmentObject private var model: ComparoModel
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var picking: Side?
    @State private var showPicker = false
    @State private var scrubValue: Double = 0

    private var compact: Bool { sizeClass == .compact }

    var body: some View {
        ScrollView {
            VStack(spacing: 44) {
                header
                Banner(text: model.bannerText)
                Text("Entendre la différence entre A et B")
                    .font(.display(compact ? 44 : 76))
                    .tracking(-1.5)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                slots
                transport
                simulator
                normalization
                footer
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

    private var header: some View {
        HStack(spacing: 12) {
            ComparoLogo()
            Text("COMPARO").font(.display(20, .medium))
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder private var slots: some View {
        let layout = compact ? AnyLayout(VStackLayout(spacing: 14)) : AnyLayout(HStackLayout(alignment: .top, spacing: 14))
        layout {
            SlotCard(side: .A, slot: model.slot(.A), active: model.active == .A, norm: model.norm,
                     normGain: model.normGain(.A), compact: compact) { pick(.A) }
            SlotCard(side: .B, slot: model.slot(.B), active: model.active == .B, norm: model.norm,
                     normGain: model.normGain(.B), compact: compact) { pick(.B) }
        }
    }

    private var transport: some View {
        VStack(spacing: 22) {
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
                    .accessibilityLabel("Écouter \(side.rawValue)")
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            .frame(maxWidth: compact ? .infinity : nil)

            PlayDisc(playing: model.playing, enabled: model.anyLoaded, size: compact ? 168 : 200) {
                model.togglePlay()
            }
            .keyboardShortcut(.space, modifiers: [])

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
            .accessibilityLabel("Position")

            HStack(alignment: .top, spacing: 12) {
                Text(model.warning)
                    .font(.text(14))
                    .foregroundStyle(Color.acWarn)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Toggle(isOn: $model.loop) { MonoLabel(text: "Boucle").foregroundStyle(Color.acMuted) }
                    .toggleStyle(.button)
                    .tint(Color.acMint)
                    .fixedSize()
            }
        }
    }

    private var simulator: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionTitle("Écouter sur")
            ForEach(SimMode.allCases) { mode in
                OptionRow(label: mode.label, selected: model.sim == mode, action: { model.setSim(mode) }) {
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
            SectionTitle("Normalisation")
            ForEach(NormMode.allCases) { mode in
                let on = model.norm == mode
                OptionRow(label: mode.label, selected: on, action: { model.setNorm(mode) }) {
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

    private var footer: some View {
        VStack(spacing: 8) {
            Text("Touchez une carte pour choisir un fichier, ou ouvrez un fichier audio depuis l’app Fichiers avec « Ouvrir dans Audio Companion ».")
            Text("Comparo lit vos fichiers sur l’appareil. Rien n’est envoyé sur Internet.")
        }
        .font(.text(15))
        .foregroundStyle(Color.acMuted)
        .multilineTextAlignment(.center)
    }
}

private struct SectionTitle: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text)
            .font(.display(48))
            .tracking(-1.5)
            .padding(.bottom, 8)
            .accessibilityAddTraits(.isHeader)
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
                    MonoLabel(text: "Piste \(side.rawValue)").foregroundStyle(muted)
                    Spacer()
                    if slot.loaded {
                        MonoLabel(text: "Changer", size: 11, tracking: 0.14)
                            .padding(.horizontal, 12).padding(.vertical, 5)
                            .overlay(Capsule().strokeBorder(lineWidth: 1))
                            .opacity(0.7)
                    }
                }
                Text(slot.name ?? "Choisir un fichier")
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
        .accessibilityLabel("Piste \(side.rawValue), \(slot.name ?? "vide")")
        .accessibilityHint("Choisir un fichier")
    }

    private var meta: String {
        if slot.loading { return "Chargement…" }
        if let e = slot.error { return e }
        if let a = slot.audio { return a.info.summary }
        return "Touchez pour choisir"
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
                    .accessibilityHint(m.truePeak > -1 ? "Crête au-dessus de −1 dBTP : risque de saturation après encodage" : "")
                }
            } else if slot.measuring {
                MonoLabel(text: "Mesure du volume…", size: 11.5, tracking: 0.1).foregroundStyle(muted)
            }
        }
    }
}
