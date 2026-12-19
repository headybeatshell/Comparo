import SwiftUI

/// Same palette as the web version: black page, cream cards, mint status, green/coral play button.
extension Color {
    init(hex: UInt32) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xff) / 255, green: Double((hex >> 8) & 0xff) / 255,
                  blue: Double(hex & 0xff) / 255, opacity: 1)
    }
    static let acBackground = Color(hex: 0x000000)
    static let acInk = Color(hex: 0xefebe6)
    static let acMuted = Color(hex: 0x8e8a85)
    static let acLine = Color(hex: 0x2c2c2c)
    static let acCard = Color(hex: 0xefebe6)
    static let acCardInk = Color(hex: 0x121212)
    static let acCardMuted = Color(hex: 0x77736d)
    static let acChip = Color(hex: 0x141414)
    static let acMint = Color(hex: 0xa9ecd5)
    static let acMintInk = Color(hex: 0x0c2a21)
    static let acCoral = Color(hex: 0xe0604f)
    static let acCoralHi = Color(hex: 0xf08c78)
    static let acGreen = Color(hex: 0x00a86b)
    static let acGreenHi = Color(hex: 0x34c88f)
    static let acWarn = Color(hex: 0xffcf5c)
    static let acWarnOnCard = Color(hex: 0x9a5a00)
}

extension Font {
    /// Large light grotesque for titles
    static func display(_ size: CGFloat, _ weight: Font.Weight = .light) -> Font { .system(size: size, weight: weight) }
    /// Body text
    static func text(_ size: CGFloat = 17) -> Font { .system(size: size, weight: .light) }
    /// Small monospaced labels (used uppercase with wide tracking)
    static func mono(_ size: CGFloat = 13) -> Font { .system(size: size, weight: .regular, design: .monospaced) }
}

/// Small monospaced uppercase label with wide letter spacing.
struct MonoLabel: View {
    let text: String
    var size: CGFloat = 13
    var tracking: CGFloat = 0.18
    var body: some View {
        Text(text.uppercased())
            .font(.mono(size))
            .tracking(size * tracking)
    }
}

/// Square cream logo with a black dot (Comparo).
struct ComparoLogo: View {
    var body: some View {
        ZStack {
            Rectangle().fill(Color.acInk)
            Circle().fill(Color.acBackground).frame(width: 18, height: 18)
        }
        .frame(width: 30, height: 30)
        .accessibilityHidden(true)
    }
}

/// Mint status banner at the top of each tool.
struct Banner: View {
    let text: String
    var body: some View {
        HStack(spacing: 12) {
            MonoLabel(text: text, size: 12, tracking: 0.16)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text("↓").font(.mono(13)).accessibilityHidden(true)
        }
        .foregroundStyle(Color.acMintInk)
        .padding(.horizontal, 16).padding(.vertical, 12)
        .background(Color.acMint, in: RoundedRectangle(cornerRadius: 8))
        .accessibilityElement(children: .combine)
    }
}

/// Big round play button: green to play, coral while playing.
struct PlayDisc: View {
    let playing: Bool
    let enabled: Bool
    var size: CGFloat
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(playing ? L("Pause") : L("Lecture"))
                .font(.display(size * 0.2))
                .foregroundStyle(.white)
                .frame(width: size, height: size)
                .background {
                    // Green with a soft glow to play; flat coral while playing
                    if playing {
                        Circle().fill(Color.acCoral)
                    } else {
                        Circle().fill(RadialGradient(colors: [.acGreen, .acGreen, .acGreenHi],
                                                     center: .center, startRadius: 0, endRadius: size / 2))
                    }
                }
                .shadow(color: Color.acGreen.opacity(enabled && !playing ? 0.4 : 0), radius: size * 0.2)
        }
        .buttonStyle(PressScale())
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.3)
    }
}

struct PressScale: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// A list row in the "Écouter sur" / "Normalisation" sections.
struct OptionRow<Trailing: View>: View {
    let label: String
    let selected: Bool
    let action: () -> Void
    @ViewBuilder var trailing: () -> Trailing
    var body: some View {
        Button(action: action) {
            HStack(spacing: 16) {
                Text(label)
                    .font(.text(20))
                    .foregroundStyle(selected ? Color.acInk : Color.acMuted)
                    .frame(maxWidth: .infinity, alignment: .leading)
                trailing()
            }
            .padding(.vertical, 18)
            .contentShape(Rectangle())
            .overlay(alignment: .bottom) { Rectangle().fill(Color.acLine).frame(height: 1) }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
