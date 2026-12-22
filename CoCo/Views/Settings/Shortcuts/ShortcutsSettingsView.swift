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
        Form {
            if let errorMessage {
                Section {
                    Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                }
            }

            Section("Chat") {
                row(.newChat)
                sendRow
                row(.stopTurn, note: "Escape also stops.")
            }

            Section("Composer") {
                row(.focusComposer)
                row(.modelPicker, note: "⌘M replaces Window › Minimize while a CoCo window is focused.")
                row(.projectPicker, note: "Available in a new, empty chat.")
            }

            Section {
                row(.searchSidebar)
                LabeledContent {
                    HStack(spacing: 8) {
                        StatusPill(title: "Coming with COCO-019")
                        Text(ShortcutAction.commandPalette.defaultBinding.displayText)
                            .foregroundStyle(.tertiary)
                    }
                } label: {
                    Text(ShortcutAction.commandPalette.title)
                    Text("Not built yet. The shortcut is held for it.")
                }
            } header: {
                Text("Navigation")
            } footer: {
                HStack {
                    Text("Shortcuts work while a CoCo window is focused.")
                    Spacer()
                    Button("Reset All") {
                        apply { try await $0.resetAll() }
                    }
                    .disabled(!isCustomized)
                }
            }
        }
        .formStyle(.grouped)
    }

    private var sendRow: some View {
        Picker(selection: Binding(
            get: { services.devicePreferences.sendsWithCommandReturn },
            set: { newValue in
                var updated = services.devicePreferences
                updated.sendsWithCommandReturn = newValue
                services.saveDevicePreferences(updated)
            }
        )) {
            Text("↩").tag(false)
            Text("⌘↩").tag(true)
        } label: {
            Text(ShortcutAction.sendMessage.title)
        }
        .pickerStyle(.segmented)
    }

    private func row(
        _ action: ShortcutAction,
        note    : String? = nil
    ) -> some View {
        LabeledContent {
            HStack(spacing: 8) {
                if services.shortcut(for: action) != action.defaultBinding {
                    Button {
                        apply { try await $0.reset(action) }
                    } label: {
                        Image(systemName: "arrow.uturn.backward")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .help("Restore \(action.defaultBinding.displayText)")
                    .accessibilityLabel("Reset \(action.title) shortcut")
                }

                ShortcutRecorderButton(
                    actionTitle: action.title,
                    binding    : services.shortcut(for: action)
                ) { recorded in
                    apply { try await $0.set(recorded, for: action) }
                }
            }
        } label: {
            Text(action.title)
            if let note {
                Text(note)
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
        .frame(width: 580, height: 560)
        .preferredColorScheme(.dark)
}
#endif
