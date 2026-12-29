#if os(macOS)
import SwiftUI

/// A project's name being written, or a file's, where the name was. Return keeps it, and a click elsewhere does unless told
/// otherwise; Escape and an empty name do not.
struct SidebarProjectNameField: View {

    private static let shape = CoCoRadii.shape(CoCoRadii.mini)

    let name    : String
    let font    : Font
    let label   : String
    /// How much of the name is selected at first, in UTF-16; nil is all of it.
    let selected: Int?
    /// Whether leaving the field, other than by Return or Escape, keeps what was written.
    let keepsOnBlur: Bool
    /// Told what is in the field as it is written.
    let onChange: ((String) -> Void)?
    /// Called once, with nil when the name stays as it was.
    let onEnd   : (String?) -> Void

    @State
    private var text: String

    @State
    private var selection: TextSelection?

    @State
    private var hasEnded = false

    @FocusState
    private var isFocused: Bool

    @Environment(\.cocoTheme)
    private var theme

    init(
        name       : String,
        font       : Font = .system(size: 12, weight: .semibold),
        label      : String = "Project name",
        selected   : Int? = nil,
        keepsOnBlur: Bool = true,
        onChange   : ((String) -> Void)? = nil,
        onEnd      : @escaping (String?) -> Void
    ) {
        self.name        = name
        self.font        = font
        self.label       = label
        self.selected    = selected
        self.keepsOnBlur = keepsOnBlur
        self.onChange    = onChange
        self.onEnd       = onEnd
        _text            = State(initialValue: name)
    }

    var body: some View {
        TextField("Name", text: $text, selection: $selection)
            .textFieldStyle(.plain)
            .font(font)
            .focused($isFocused)
            // Taking the keyboard selects all of it.
            .onAppear { isFocused = true }
            .onChange(of: text) { _, text in onChange?(text) }
            .onSubmit { end(keeping: true) }
            .onChange(of: isFocused) { _, isFocused in
                if isFocused { select() } else { end(keeping: keepsOnBlur) }
            }
            // Scrolled away, or its group was closed.
            .onDisappear { end(keeping: keepsOnBlur) }
            .padding(.vertical, 3)
            // Around the words, which stay where they were.
            .background {
                Self.shape
                    .fill(Color.primary.opacity(0.07))
                    .strokeBorder(Color(theme.accentColorName).opacity(0.7))
                    .padding(.horizontal, -5)
            }
            // A button does not take the keyboard, so a click on one says nothing to the field.
            .background { OutsideDismissal(isActive: true, onDismiss: { end(keeping: false) }, onOutside: { end(keeping: keepsOnBlur) }) }
            .accessibilityLabel(label)
    }

    /// After the field has selected all of it, which it does as it takes the keyboard.
    private func select() {
        guard let selected else { return }

        Task {
            guard let range = Range(NSRange(location: 0, length: selected), in: text) else { return }

            selection = TextSelection(range: range)
        }
    }

    private func end(keeping: Bool) {
        guard !hasEnded else { return }

        hasEnded = true
        onEnd(keeping ? ChatTitleField.name(from: text, replacing: name) : nil)
    }
}
#endif
