import SwiftUI

/// The capsule search box: magnifying glass, text field with the 完成 bar on its keyboard, and a clear button.
/// The clear button only fades, so nothing is inserted or removed while typing (that can drop the field's focus).
struct SearchBox: View {
    let placeholder: String
    @Binding var text: String
    @Binding var focused: Bool
    let fieldIdentifier: String
    /// Return (the search key) or 完成 was tapped.
    let onDone: () -> Void

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
            DoneBarTextField(placeholder: placeholder, text: $text, focused: $focused,
                             returnKey: .search, onDone: onDone)
                .accessibilityIdentifier(fieldIdentifier)
                .accessibilityAddTraits(.isSearchField)
            Button {
                text = ""
            } label: {
                Image(systemName: "xmark.circle.fill")
            }
            .foregroundStyle(.secondary)
            .opacity(text.isEmpty ? 0 : 1)
            .disabled(text.isEmpty)
            .accessibilityLabel("清除")
            .accessibilityHidden(text.isEmpty)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(Color(.tertiarySystemFill), in: Capsule())
        .contentShape(Capsule())
        .onTapGesture { focused = true }
    }
}

extension View {
    /// Pins a search box for the 目录 above the list, and opens the sheet fully while typing so the keyboard
    /// leaves room for the results.
    func tocSearchBox(text: Binding<String>) -> some View { modifier(TocSearchBox(text: text)) }
}

private struct TocSearchBox: ViewModifier {
    @Binding var text: String
    @State private var focused = false
    @State private var detent = PresentationDetent.medium

    func body(content: Content) -> some View {
        content
            .safeAreaInset(edge: .top, spacing: 0) {
                SearchBox(placeholder: "搜索目录", text: $text, focused: $focused,
                          fieldIdentifier: "tocSearchField") { focused = false }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .background(.bar)
            }
            .onChange(of: focused) { _, focused in
                if focused { detent = .large }
            }
            .presentationDetents([.medium, .large], selection: $detent)
    }
}
