import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

/// Activité en direct « C'est pinné » (essai) : sur l'écran verrouillé et dans la Dynamic Island,
/// des pastilles pour ranger le pin posé par Pin express, et « Plus tard ».
struct SortLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: SortActivityAttributes.self) { context in
            SortActivityLockView(attributes: context.attributes, state: context.state)
                .activityBackgroundTint(SortActivityColors.paper)
                .activitySystemActionForegroundColor(SortActivityColors.ink)
                .widgetURL(SortActivitySettings.sortURL)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    SortActivityMark(size: 36)
                }
                DynamicIslandExpandedRegion(.center) {
                    SortActivityTitle(attributes: context.attributes, state: context.state, onDark: true)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    SortActivityPills(attributes: context.attributes, state: context.state)
                }
            } compactLeading: {
                SortActivityMark(size: 22)
            } compactTrailing: {
                Text(context.state.filedName ?? "À trier")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(SortActivityColors.yellow)
                    .lineLimit(1)
            } minimal: {
                SortActivityMark(size: 22)
            }
            .widgetURL(SortActivitySettings.sortURL)
        }
    }
}

// MARK: - Écran verrouillé

struct SortActivityLockView: View {
    let attributes: SortActivityAttributes
    let state: SortActivityAttributes.ContentState

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                SortActivityMark(size: 40)
                SortActivityTitle(attributes: attributes, state: state, onDark: false)
                Spacer(minLength: 0)
            }
            SortActivityPills(attributes: attributes, state: state)
        }
        .padding(16)
    }
}

struct SortActivityMark: View {
    let size: CGFloat

    var body: some View {
        BrandPinMark(width: size * 0.62)
            .foregroundStyle(SortActivityColors.ink)
            .frame(width: size, height: size)
            .background(SortActivityColors.yellow, in: Circle())
            .accessibilityHidden(true)
    }
}

struct SortActivityTitle: View {
    let attributes: SortActivityAttributes
    let state: SortActivityAttributes.ContentState
    let onDark: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(state.filedName == nil ? "C'est pinné" : "Rangé dans \(state.filedName ?? "")")
                .font(.headline)
                .foregroundStyle(onDark ? .white : SortActivityColors.ink)
                .lineLimit(1)
            Text(attributes.placeName)
                .font(.subheadline)
                .foregroundStyle(onDark ? Color.white.opacity(0.7) : SortActivityColors.ink.opacity(0.6))
                .lineLimit(1)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Les pastilles de Pinlist (trois par ligne) et « Plus tard ». Une fois rangé : rien de plus.
struct SortActivityPills: View {
    let attributes: SortActivityAttributes
    let state: SortActivityAttributes.ContentState

    private enum Item: Hashable {
        case pinlist(SortActivityAttributes.Pinlist)
        case later
    }

    private var rows: [[Item]] {
        let items = attributes.pinlists.map(Item.pinlist) + [.later]
        return stride(from: 0, to: items.count, by: 3).map { Array(items[$0..<min($0 + 3, items.count)]) }
    }

    var body: some View {
        if state.filedName == nil {
            VStack(spacing: 8) {
                ForEach(rows, id: \.self) { row in
                    HStack(spacing: 8) {
                        ForEach(row, id: \.self) { item in
                            pill(item)
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func pill(_ item: Item) -> some View {
        switch item {
        case .pinlist(let list):
            Button(intent: FilePinIntent(pinID: attributes.pinID, pinlistID: list.id)) {
                Text(list.name)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(SortActivityColors.foreground(on: list.colorHex))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity)
                    .frame(height: 38)
                    .background(SortActivityColors.color(list.colorHex), in: Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Ranger dans \(list.name)")
        case .later:
            Button(intent: SortLaterIntent(pinID: attributes.pinID)) {
                Text("Plus tard")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(SortActivityColors.ink)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity)
                    .frame(height: 38)
                    .background(Color.white, in: Capsule())
            }
            .buttonStyle(.plain)
        }
    }
}
