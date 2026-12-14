import DzzCore
import SwiftUI

/// 目录 of a chanting text: its passage titles, with a search box on top.
struct ChantContentsSheet: View {
    let rows: [ChantRow]
    /// The passage being read.
    let currentID: Int?
    let onPick: (ChantRow) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    private var shown: [ChantRow] {
        guard let found = TitleSearch(rows.map(\.text)).matches(query) else { return rows }
        return rows.indices.filter(found.contains).map { rows[$0] }
    }

    var body: some View {
        let shown = shown
        NavigationStack {
            List(shown) { row in
                Button {
                    onPick(row)
                    dismiss()
                } label: {
                    HStack {
                        Text(row.text).foregroundStyle(.primary)
                        Spacer()
                        if row.id == currentID {
                            Image(systemName: "checkmark").foregroundStyle(.tint)
                        }
                    }
                }
            }
            .accessibilityIdentifier("tocList")
            .overlay {
                if shown.isEmpty, !query.isEmpty { ContentUnavailableView.search(text: query) }
            }
            .tocSearchBox(text: $query)
            .navigationTitle("目录")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } }
            }
        }
    }
}
