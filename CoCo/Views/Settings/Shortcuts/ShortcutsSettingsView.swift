#if os(macOS)
import SwiftUI

/// Records and resets the shortcuts for CoCo's core actions.
struct ShortcutsSettingsView: View {

    let services: AppServices

    @State
    private var errorMessage: String?

    @State
    private var isAskingToReset = false

    private var isCustomized: Bool {
        services.shortcuts != ShortcutBindingsStore.defaults
    }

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
                    SettingsSegmented(
                        title    : ShortcutAction.sendMessage.title,
                        values   : [false, true],
                        label    : Self.sendKey,
                        selection: sendsWithCommandReturn
                    )
                }
                row(.stopTurn)
            }

            SettingsSection(title: "Composer", footer: composerFooter) {
                row(.focusComposer)
                row(.modelPicker)
                row(.projectPicker)
            }

            SettingsSection(title: "Navigation", footer: "Shortcuts work while a CoCo window is focused.") {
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
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    isAskingToReset = true
                } label: {
                    Image(systemName: "arrow.counterclockwise")
                        .font(.system(size: 12, weight: .medium))
                        .opacity(isCustomized ? 1 : 0.4)
                        .frame(width: SettingsRowMetrics.toolbarHeight, height: SettingsRowMetrics.toolbarHeight)
                        .contentShape(Circle())
                        .glassEffect(.regular.interactive(isCustomized), in: .circle)
                }
                .buttonStyle(SteadyButtonStyle())
                .disabled(!isCustomized)
                .help("Reset All Shortcuts")
                .accessibilityLabel("Reset All Shortcuts")
                .confirmationDialog("Reset all shortcuts?", isPresented: $isAskingToReset) {
                    Button("Reset All Shortcuts", role: .destructive) {
                        apply { try await $0.resetAll() }
                    }
                } message: {
                    Text("Every shortcut goes back to its default.")
                }
            }
            .sharedBackgroundVisibility(.hidden)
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
    ShortcutsSettingsView(services: .makePreviewServices())
        .frame(width: 640, height: 640)
        .preferredColorScheme(.dark)
}
#endif
