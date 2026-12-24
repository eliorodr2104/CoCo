#if os(macOS)
import SwiftUI

/// Records and resets the shortcuts for CoCo's core actions.
struct ShortcutsSettingsView: View {

    let services: AppServices

    @State
    private var errorMessage: String?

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

            SettingsSection(title: "Chat") {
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
                row(.stopTurn, note: "Escape also stops.")
            }

            SettingsSection(title: "Composer") {
                row(.focusComposer)
                row(.modelPicker, note: "⌘M replaces Window › Minimize while a CoCo window is focused.")
                row(.projectPicker, note: "Available in a new, empty chat.")
            }

            SettingsSection(title: "Navigation") {
                row(.searchSidebar)
                SettingsRow(
                    .shortcut(.commandPalette),
                    detail: "Not built yet. Its shortcut is reserved."
                ) {
                    HStack(spacing: 8) {
                        StatusPill(title: "Coming soon")
                        Text(ShortcutAction.commandPalette.defaultBinding.displayText)
                            .font(.system(size: 12.5))
                            .foregroundStyle(SettingsInk.quiet)
                    }
                }
            }

            HStack {
                Text("Shortcuts work while a CoCo window is focused.")
                    .font(.system(size: 11))
                    .foregroundStyle(SettingsInk.quiet)
                Spacer()
                Button("Reset All") {
                    apply { try await $0.resetAll() }
                }
                .disabled(!isCustomized)
            }
            .padding(.horizontal, SettingsRowMetrics.inset)
        }
    }

    private nonisolated static func sendKey(withCommand: Bool) -> String {
        withCommand ? "⌘↩" : "↩"
    }

    private func row(
        _ action: ShortcutAction,
        note    : String? = nil
    ) -> some View {
        SettingsRow(.shortcut(action), detail: note) {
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
