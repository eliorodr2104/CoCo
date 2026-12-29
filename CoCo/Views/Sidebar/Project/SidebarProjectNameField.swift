#if os(macOS)
import SwiftUI

/// The project's name being written, where the name was. Return or a click elsewhere keeps it, Escape and an empty name
/// do not.
struct SidebarProjectNameField: View {

    private static let shape = CoCoRadii.shape(CoCoRadii.mini)

    let name : String
    /// Called once, with nil when the name stays as it was.
    let onEnd: (String?) -> Void

    @State
    private var text: String

    @State
    private var hasEnded = false

    @FocusState
    private var isFocused: Bool

    @Environment(\.cocoTheme)
    private var theme

    init(name: String, onEnd: @escaping (String?) -> Void) {
        self.name  = name
        self.onEnd = onEnd
        _text      = State(initialValue: name)
    }

    var body: some View {
        TextField("Name", text: $text)
            .textFieldStyle(.plain)
            .font(.system(size: 12, weight: .semibold))
            .focused($isFocused)
            // Taking the keyboard selects all of it.
            .onAppear { isFocused = true }
            .onSubmit { end(keeping: true) }
            .onChange(of: isFocused) { _, isFocused in
                if !isFocused { end(keeping: true) }
            }
            // Scrolled away, or its group was closed.
            .onDisappear { end(keeping: true) }
            .padding(.vertical, 3)
            // Around the words, which stay where they were.
            .background {
                Self.shape
                    .fill(Color.primary.opacity(0.07))
                    .strokeBorder(Color(theme.accentColorName).opacity(0.7))
                    .padding(.horizontal, -5)
            }
            // A button does not take the keyboard, so a click on one says nothing to the field.
            .background { OutsideDismissal(isActive: true, onDismiss: { end(keeping: false) }, onOutside: { end(keeping: true) }) }
            .accessibilityLabel("Project name")
    }

    private func end(keeping: Bool) {
        guard !hasEnded else { return }

        hasEnded = true
        onEnd(keeping ? ChatTitleField.name(from: text, replacing: name) : nil)
    }
}
#endif
