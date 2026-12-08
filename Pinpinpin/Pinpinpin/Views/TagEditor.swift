import SwiftUI

// MARK: - Pastille de tag

struct TagChip: View {
    let tag: String
    /// Affiche une croix pour retirer le tag.
    var onRemove: (() -> Void)?

    var body: some View {
        HStack(spacing: 6) {
            Text("#\(tag)")
                .pinFont(.subtitle)
                .lineLimit(1)
            if let onRemove {
                Button(action: onRemove) {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .semibold))
                        .frame(width: 22, height: 22)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Retirer le tag \(tag)")
            }
        }
        .foregroundStyle(.ink)
        .padding(.leading, 12)
        .padding(.trailing, onRemove == nil ? 12 : 4)
        .frame(height: 32)
        .background(.lilac, in: Capsule())
    }
}

/// Suggestion de tag : pastille au trait, un toucher l'ajoute.
struct TagSuggestionChip: View {
    let tag: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: "plus")
                    .font(.system(size: 11, weight: .semibold))
                Text("#\(tag)")
                    .pinFont(.subtitle)
                    .lineLimit(1)
            }
            .foregroundStyle(.ink)
            .padding(.horizontal, 12)
            .frame(height: 32)
            .background(.card, in: Capsule())
            .overlay(Capsule().strokeBorder(.rule, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Ajouter le tag \(tag)")
    }
}

// MARK: - Éditeur de tags

/// Tags d'un pin : pastilles à retirer, champ pour en ajouter (Entrée ou virgule),
/// et les tags déjà utilisés ailleurs en suggestion.
struct TagEditor: View {
    @Binding var tags: [String]
    /// Tags existants, du plus utilisé au moins utilisé.
    var suggestions: [String] = []

    @State private var draft = ""
    @FocusState private var isFocused: Bool

    private var visibleSuggestions: [String] {
        let query = PinTags.normalize(draft)
        return suggestions
            .filter { tag in !tags.contains { PinTags.same($0, tag) } }
            .filter { tag in
                guard let query else { return true }
                return tag.range(of: query, options: [.caseInsensitive, .diacriticInsensitive]) != nil
            }
            .prefix(10)
            .map { $0 }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            Text("Tags")
                .pinFont(.label)
                .foregroundStyle(.muted)
            FlowLayout(spacing: Spacing.s) {
                ForEach(tags, id: \.self) { tag in
                    TagChip(tag: tag) {
                        withAnimation(.snappy) { tags.removeAll { $0 == tag } }
                    }
                }
                field
            }
            if !visibleSuggestions.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: Spacing.s) {
                        ForEach(visibleSuggestions, id: \.self) { tag in
                            TagSuggestionChip(tag: tag) { add(tag) }
                        }
                    }
                }
                .scrollClipDisabled()
            }
        }
        .padding(Spacing.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.card, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
    }

    private var field: some View {
        TextField("Tag", text: $draft, prompt: Text("Ajouter un tag"))
            .pinFont(.subtitle)
            .foregroundStyle(.ink)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .submitLabel(.done)
            .focused($isFocused)
            .frame(minWidth: 130)
            .fixedSize()
            .frame(height: 32)
            .onSubmit {
                // Un tag saisi : on le valide et on garde le clavier pour le suivant.
                // Champ vide : Entrée ferme le clavier.
                guard PinTags.normalize(draft) != nil else { draft = ""; return }
                add(draft)
                isFocused = true
            }
            .onChange(of: draft) { _, text in
                // Une virgule valide le tag en cours.
                guard text.contains(",") else { return }
                let parts = text.split(separator: ",", omittingEmptySubsequences: false)
                for part in parts.dropLast() { add(String(part), clearDraft: false) }
                draft = String(parts.last ?? "")
            }
    }

    private func add(_ raw: String, clearDraft: Bool = true) {
        withAnimation(.snappy) { tags = PinTags.adding(raw, to: tags) }
        if clearDraft { draft = "" }
    }
}

// MARK: - Mise en page en lignes (les pastilles passent à la ligne)

struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(width: proposal.width ?? .infinity, subviews: subviews)
        let width = rows.map(\.width).max() ?? 0
        let height = rows.map(\.height).reduce(0, +) + spacing * CGFloat(max(rows.count - 1, 0))
        return CGSize(width: proposal.width ?? width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in arrange(width: bounds.width, subviews: subviews) {
            var x = bounds.minX
            for index in row.indices {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(at: CGPoint(x: x, y: y + (row.height - size.height) / 2),
                                      proposal: ProposedViewSize(width: min(size.width, bounds.width),
                                                                 height: size.height))
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private struct Row {
        var indices: [Int] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private func arrange(width maxWidth: CGFloat, subviews: Subviews) -> [Row] {
        var rows: [Row] = []
        var current = Row()
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            let needed = current.indices.isEmpty ? size.width : current.width + spacing + size.width
            if needed > maxWidth, !current.indices.isEmpty {
                rows.append(current)
                current = Row()
            }
            current.width = current.indices.isEmpty ? min(size.width, maxWidth) : current.width + spacing + size.width
            current.height = max(current.height, size.height)
            current.indices.append(index)
        }
        if !current.indices.isEmpty { rows.append(current) }
        return rows
    }
}

#if DEBUG
#Preview("Tags") {
    @Previewable @State var tags = ["brunch", "terrasse"]
    TagEditor(tags: $tags, suggestions: ["vue", "brunch", "pas cher", "à tester"])
        .padding()
        .background(.paper)
}
#endif
