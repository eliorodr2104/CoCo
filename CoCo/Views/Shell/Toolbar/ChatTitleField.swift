#if os(macOS)
import SwiftUI

/// The chat's name being written. Return or a click elsewhere keeps it, Escape and an empty name do not.
struct ChatTitleField: View {

    let title: String
    /// Called once, with nil when the name stays as it was.
    let onEnd: (String?) -> Void

    @State
    private var text: String

    @State
    private var hasEnded = false

    @FocusState
    private var isFocused: Bool

    init(title: String, onEnd: @escaping (String?) -> Void) {
        self.title = title
        self.onEnd = onEnd
        _text      = State(initialValue: title)
    }

    var body: some View {
        TextField("Name", text: $text)
            .textFieldStyle(.plain)
            .font(.system(size: 13, weight: .semibold))
            .frame(width: 260)
            .focused($isFocused)
            .onAppear { isFocused = true }
            .onSubmit { end(keeping: true) }
            .onExitCommand { end(keeping: false) }
            .onChange(of: isFocused) { _, isFocused in
                if !isFocused { end(keeping: true) }
            }
            .accessibilityLabel("Chat name")
    }

    private func end(keeping: Bool) {
        guard !hasEnded else { return }

        hasEnded = true
        onEnd(keeping ? Self.name(from: text, replacing: title) : nil)
    }

    /// The name to give, or nil when there is nothing to change.
    static func name(from text: String, replacing title: String) -> String? {
        let name = text.split(whereSeparator: \.isNewline).joined(separator: " ").trimmingCharacters(in: .whitespaces)
        return name.isEmpty || name == title ? nil : name
    }
}
#endif
