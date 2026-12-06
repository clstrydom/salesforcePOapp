import SwiftUI

/// A search box with a short list of matches under it (type-ahead), for
/// picking one item from a long list such as suppliers or products.
/// Shows up to `limit` matches while the box has focus or holds text; tap a
/// match to choose it. Once chosen, the item shows as a row with a clear button.
struct TypeaheadField<Item: Identifiable & Hashable>: View {
    let placeholder: String
    let items: [Item]
    @Binding var selection: Item?
    /// Text the search runs against (name, code, city...).
    let searchText: (Item) -> String
    let title: (Item) -> String
    var subtitle: (Item) -> String? = { _ in nil }
    var limit = 7

    @State private var query = ""
    @FocusState private var focused: Bool

    private var matches: [Item] {
        let terms = query.lowercased().split(separator: " ").map(String.init)
        let found = terms.isEmpty
            ? items
            : items.filter { item in
                let haystack = searchText(item).lowercased()
                return terms.allSatisfy { haystack.contains($0) }
            }
        return Array(found.prefix(limit))
    }

    private var totalMatches: Int {
        let terms = query.lowercased().split(separator: " ").map(String.init)
        guard !terms.isEmpty else { return items.count }
        return items.filter { item in
            let haystack = searchText(item).lowercased()
            return terms.allSatisfy { haystack.contains($0) }
        }.count
    }

    var body: some View {
        if let selected = selection {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title(selected))
                    if let sub = subtitle(selected), !sub.isEmpty {
                        Text(sub).font(.caption).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                Button {
                    selection = nil
                    query = ""
                    focused = true
                } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Clear \(placeholder.lowercased())")
            }
        } else {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField(placeholder, text: $query)
                        .focused($focused)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                        .submitLabel(.search)
                        .onSubmit { if let first = matches.first { choose(first) } }
                }
                if focused || !query.isEmpty {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(matches) { item in
                            Button { choose(item) } label: {
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(title(item)).foregroundStyle(.primary)
                                    if let sub = subtitle(item), !sub.isEmpty {
                                        Text(sub).font(.caption).foregroundStyle(.secondary)
                                    }
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.vertical, 6)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.borderless)
                            Divider()
                        }
                        if matches.isEmpty {
                            Text("No matches").font(.footnote).foregroundStyle(.secondary).padding(.vertical, 6)
                        } else if totalMatches > matches.count {
                            Text("\(totalMatches - matches.count) more. Keep typing to narrow down.")
                                .font(.caption).foregroundStyle(.secondary).padding(.vertical, 6)
                        }
                    }
                    .padding(.top, 6)
                }
            }
        }
    }

    private func choose(_ item: Item) {
        selection = item
        query = ""
        focused = false
    }
}
