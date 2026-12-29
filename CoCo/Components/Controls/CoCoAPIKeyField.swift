#if os(macOS)
import SwiftUI

/// API key input. At rest a stored or typed key shows as a masked preview, focusing it edits
/// behind a `SecureField`, and the eye reveals it in clear. It never logs or persists the key:
/// saving belongs to the caller through `onSave`.
struct CoCoAPIKeyField: View {

    var title               : String = "API key"
    var placeholder         : String = "Paste your API key"
    @Binding
    var key                 : String
    var isSaved             : Bool = false
    var error               : String?
    /// Opt in only when the caller really does store the key in the Keychain.
    var showsKeychainCaption: Bool = false
    var onSave              : (() -> Void)?

    @State
    private var isRevealed = false

    /// Bridges the tick where focus is lost while `SecureField` and `TextField` swap.
    @State
    private var isRefocusing = false

    @FocusState
    private var isFocused: Bool

    @Environment(\.accessibilityReduceMotion)
    private var reduceMotion

    private var preview: (prefix: String, hiddenCount: Int, suffix: String)? {
        guard !isRevealed, !isFocused, !isRefocusing else { return nil }
        return Self.maskedPreview(for: key)
    }

    private var crossTransition: AnyTransition {
        reduceMotion ? .opacity : AnyTransition(.blurReplace)
    }

    private var crossAnimation: Animation {
        .easeOut(duration: reduceMotion ? 0.12 : 0.2)
    }

    /// The only parts of `key` that may be shown while it is hidden. Short keys give away at most
    /// two trailing characters, and a prefix appears only once at least half of the key stays hidden.
    nonisolated static func maskedPreview(for key: String) -> (prefix: String, hiddenCount: Int, suffix: String)? {
        let characters = Array(key.trimmingCharacters(in: .whitespacesAndNewlines))
        guard !characters.isEmpty else { return nil }

        let (lead, tail) = switch characters.count {
        case ...4:   (0, 0)
        case 5...8:  (0, 2)
        case 9...15: (0, 4)
        default:     (4, 4)
        }
        return (
            String(characters.prefix(lead)),
            characters.count - lead - tail,
            String(characters.suffix(tail))
        )
    }

    var body: some View {
        VStack(
            alignment: .leading,
            spacing  : 6
        ) {
            fieldRow
                .modifier(
                    CoCoFieldChrome(
                        title          : title,
                        error          : error,
                        trailingPadding: 4,
                        isFocused      : $isFocused
                    )
                )

            if showsKeychainCaption || onSave != nil {
                footer
            }
        }
    }

    private var fieldRow: some View {
        HStack(spacing: 6) {
            ZStack(alignment: .leading) {
                Group {
                    if isRevealed {
                        TextField(placeholder, text: $key)
                            .transition(crossTransition)
                    } else {
                        SecureField(placeholder, text: $key)
                            .transition(crossTransition)
                    }
                }
                .textFieldStyle(.plain)
                .autocorrectionDisabled()
                .focused($isFocused)
                .onSubmit(save)
                .accessibilityLabel(title)
                .opacity(preview == nil ? 1 : 0)

                if let preview {
                    maskedLabel(preview)
                        .transition(crossTransition)
                }
            }
            .font(.system(size: 12.5, design: .monospaced))
            .frame(maxWidth: .infinity, alignment: .leading)

            revealButton
        }
        .animation(crossAnimation, value: isRevealed)
        .animation(crossAnimation, value: preview == nil)
    }

    private func maskedLabel(_ preview: (prefix: String, hiddenCount: Int, suffix: String)) -> some View {
        HStack(spacing: 4) {
            // An empty `Text` would still take the stack spacing and indent short keys.
            if !preview.prefix.isEmpty {
                Text(preview.prefix)
            }
            // Bullets only, never key characters. Capped so long keys keep the suffix in view.
            Text(String(repeating: "•", count: min(preview.hiddenCount, 11)))
                .foregroundStyle(.secondary)
                .blur(radius: 1.2)
            Text(preview.suffix)
        }
        .lineLimit(1)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .onTapGesture {
            isFocused = true
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(preview.suffix.isEmpty ? "Hidden" : "Hidden, ends in \(preview.suffix)")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction {
            isFocused = true
        }
    }

    private var revealButton: some View {
        Button(action: toggleReveal) {
            Image(systemName: isRevealed ? "eye.slash" : "eye")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.secondary)
                .contentTransition(reduceMotion ? .opacity : .symbolEffect(.replace))
                .frame(width: 24, height: 24)
                .contentShape(CoCoRadii.shape(CoCoRadii.concentric(outer: CoCoRadii.control, padding: 4)))
        }
        .buttonStyle(.plain)
        .help(isRevealed ? "Hide key" : "Show key")
        .accessibilityLabel(isRevealed ? "Hide API key" : "Show API key")
    }

    private var footer: some View {
        HStack(spacing: 8) {
            if showsKeychainCaption {
                Label("Stored in your macOS Keychain.", systemImage: "lock.fill")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 0)

            if isSaved {
                Label("Saved", systemImage: "checkmark.circle.fill")
                    .font(.caption)
                    .foregroundStyle(.green)
            } else if onSave != nil {
                Button("Save", action: save)
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.capsule)
                    .controlSize(.small)
                    .disabled(Self.maskedPreview(for: key) == nil)
            }
        }
    }

    private func toggleReveal() {
        let wasFocused = isFocused
        isRefocusing = wasFocused
        isRevealed.toggle()
        guard wasFocused else { return }
        // The replacement field exists only after this update, so focus it on the next turn.
        Task { @MainActor in
            isFocused    = true
            isRefocusing = false
        }
    }

    private func save() {
        guard let onSave, Self.maskedPreview(for: key) != nil else { return }
        isRevealed = false
        isFocused  = false
        onSave()
    }
}

#Preview("CoCo API Key Field · Dark") {
    @Previewable @State var typed = "sk-proj-preview-not-a-real-key-4f9a"
    VStack(spacing: 18) {
        CoCoAPIKeyField(key: .constant(""), onSave: {})
        CoCoAPIKeyField(key: $typed, showsKeychainCaption: true, onSave: {})
        CoCoAPIKeyField(key: .constant("AIza-preview-not-a-real-key-9zQ1"), isSaved: true, showsKeychainCaption: true)
        CoCoAPIKeyField(key: .constant("short"), error: "That key looks too short.")
    }
    .padding()
    .frame(width: 360)
    .preferredColorScheme(.dark)
}

#Preview("CoCo API Key Field · Light") {
    @Previewable @State var typed = "sk-proj-preview-not-a-real-key-4f9a"
    VStack(spacing: 18) {
        CoCoAPIKeyField(key: .constant(""), onSave: {})
        CoCoAPIKeyField(key: $typed, showsKeychainCaption: true, onSave: {})
        CoCoAPIKeyField(key: .constant("AIza-preview-not-a-real-key-9zQ1"), isSaved: true, showsKeychainCaption: true)
        CoCoAPIKeyField(key: .constant("short"), error: "That key looks too short.")
    }
    .padding()
    .frame(width: 360)
    .preferredColorScheme(.light)
}
#endif
