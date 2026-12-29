#if os(macOS)
import SwiftUI

/// Records and resets the shortcuts for CoCo's core actions.
struct ShortcutsSettingsView: View {

    private static let editorActions: [ShortcutAction] = [
        .increaseFontSize, .decreaseFontSize, .resetFontSize,
        .toggleComment, .duplicateLine, .moveLineUp, .moveLineDown,
        .findInFile, .findNext, .findPrevious, .goToLine,
        .saveFile, .closeTab, .closeAllTabs, .previousTab, .nextTab,
    ]

    let services: AppServices

    @State
    private var errorMessage: String?

    /// Set by the button in the window's toolbar.
    @Binding
    var isAskingToReset: Bool

    var body: some View {
        SettingsPane {
            if let errorMessage {
                SettingsSection(title: "Needs attention") {
                    SettingsNotice(message: errorMessage) { EmptyView() }
                }
            }

            SettingsSection(title: "Chat", footer: "Escape also stops a turn.") {
                row(.newChat)
                SettingsScopedRow(
                    item      : .shortcut(.sendMessage),
                    preference: .sendsWithCommandReturn,
                    services  : services,
                    name      : Self.sendKey
                ) { sendsWithCommandReturn in
                    sendKeyPicker(sendsWithCommandReturn)
                }
                row(.stopTurn)
            }

            SettingsSection(title: "Composer", footer: composerFooter) {
                row(.focusComposer)
                row(.modelPicker)
                row(.projectPicker)
            }

            SettingsSection(title: "Files", footer: "Undo Agent Change is for the lines the caret is in, or goes to the next ones.") {
                row(.commentLines)
                row(.undoAgentChange)
            }

            SettingsSection(
                title : "Editor",
                footer: "Where Find in File and Search Sidebar have one shortcut, the file is searched while its text has the keyboard."
            ) {
                ForEach(Self.editorActions) { row($0) }
            }

            SettingsSection(title: "Navigation", footer: "Shortcuts work while a CoCo window is focused.") {
                row(.switchFiles)
                row(.searchSidebar)
                SettingsRow(.shortcut(.commandPalette)) {
                    HStack(spacing: 8) {
                        StatusPill(title: "Coming soon")
                        Text(ShortcutAction.commandPalette.defaultBinding.displayText)
                            .font(.system(size: 12.5))
                            .foregroundStyle(SettingsInk.quiet)
                    }
                }
            }
        }
        .confirmationDialog("Reset all shortcuts?", isPresented: $isAskingToReset) {
            Button("Reset All Shortcuts", role: .destructive) {
                apply { try await $0.resetAll() }
            }
        } message: {
            Text("Every shortcut goes back to its default.")
        }
    }

    /// The first part only holds while the picker has its own keys.
    private var composerFooter: String {
        let projects = "Project Picker works in a new, empty chat."
        guard services.shortcut(for: .modelPicker) == ShortcutAction.modelPicker.defaultBinding else { return projects }

        return "⌘M opens Model Picker instead of minimizing the window. " + projects
    }

    private nonisolated static func sendKey(withCommand: Bool) -> String {
        withCommand ? "⌘↩" : "↩"
    }

    /// Two keys to choose from, in the box of a `ShortcutRecorderButton`.
    private func sendKeyPicker(_ sendsWithCommandReturn: Binding<Bool>) -> some View {
        let title = ShortcutAction.sendMessage.title
        let key   = Self.sendKey(withCommand: sendsWithCommandReturn.wrappedValue)

        return Menu {
            Picker(title, selection: sendsWithCommandReturn) {
                ForEach([false, true], id: \.self) { Text(Self.sendKey(withCommand: $0)).tag($0) }
            }
            .pickerStyle(.inline)
            .labelsHidden()
        } label: {
            Text(key)
                .font(.callout.weight(.medium).monospacedDigit())
                // The recorder's width, with the chevron inside it so the key stays centered.
                .frame(width: 96)
                .overlay(alignment: .trailing) {
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
        }
        .menuStyle(.button)
        .menuIndicator(.hidden)
        // The pane's switch style would otherwise draw the menu's items, which leaves them blank.
        .toggleStyle(.automatic)
        .fixedSize()
        .help("Choose the key that sends a message")
        .accessibilityLabel("\(title) shortcut")
        .accessibilityValue(key)
    }

    private func row(_ action: ShortcutAction) -> some View {
        SettingsRow(.shortcut(action)) {
            HStack(spacing: 8) {
                if services.shortcut(for: action) != action.defaultBinding {
                    Button("Reset \(action.title) shortcut", systemImage: "arrow.uturn.backward") {
                        apply { try await $0.reset(action) }
                    }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.plain)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(SettingsInk.quiet)
                    .help("Restore \(action.defaultBinding.displayText)")
                }

                ShortcutRecorderButton(
                    actionTitle: action.title,
                    binding    : services.shortcut(for: action)
                ) { recorded in
                    apply { try await $0.set(recorded, for: action) }
                }
            }
        }
    }

    private func apply(
        _ change: @escaping @Sendable (ShortcutBindingsStore) async throws -> [ShortcutAction: ShortcutBinding]
    ) {
        Task {
            do {
                services.shortcuts = try await change(services.shortcutStore)
                errorMessage = nil
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}

#Preview("Shortcuts Settings · Dark") {
    ShortcutsSettingsView(services: .makePreviewServices(), isAskingToReset: .constant(false))
        .frame(width: 640, height: 640)
        .preferredColorScheme(.dark)
}
#endif
