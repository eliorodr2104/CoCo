#if os(macOS)
import SwiftUI
import UniformTypeIdentifiers

/// What a provider is started with, to change by hand.
struct ProviderLaunchProfile: View {

    let profile: ProviderProfile
    let onSave : (ProviderProfile) -> Void
    let onReset: () -> Void

    @State
    private var executableDraft: String

    @State
    private var argumentsDraft: String

    @State
    private var isExecutablePickerPresented = false

    init(
        profile: ProviderProfile,
        onSave : @escaping (ProviderProfile) -> Void,
        onReset: @escaping () -> Void
    ) {
        self.profile = profile
        self.onSave  = onSave
        self.onReset = onReset
        _executableDraft = State(initialValue: profile.executable)
        _argumentsDraft  = State(initialValue: profile.arguments.joined(separator: "\n"))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 10) {
                CoCoTextField(
                    title       : "Executable",
                    placeholder : "Name or path",
                    text        : $executableDraft,
                    isMonospaced: true,
                    error       : hasExecutable ? nil : "Enter a name or a path."
                )
                Button("Choose…") {
                    isExecutablePickerPresented = true
                }
                // Level with the box, under its title.
                .padding(.top, 22)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Arguments (one literal argument per line)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                TextEditor(text: $argumentsDraft)
                    .font(.system(size: 12, design: .monospaced))
                    .scrollContentBackground(.hidden)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 8)
                    .frame(height: 72)
                    .background(Color.primary.opacity(SettingsInk.field), in: CoCoRadii.shape(CoCoRadii.control))
                    .overlay {
                        CoCoRadii.shape(CoCoRadii.control)
                            .strokeBorder(Color.primary.opacity(0.16))
                            .allowsHitTesting(false)
                    }
                    .accessibilityLabel("Arguments, one per line")
            }

            HStack(spacing: 8) {
                Button("Save Override", action: save)
                    .disabled(!hasExecutable || draft == profile)
                Button("Reset Default", action: onReset)
                    .disabled(profile == ProviderProfile.defaultProfiles[profile.provider])
                Spacer(minLength: 8)
                Text("Used from the next connection.")
                    .font(.system(size: 11))
                    .foregroundStyle(SettingsInk.quiet)
                    .help("Overrides are saved locally in Application Support. Answers under way finish with the earlier settings.")
            }
        }
        .onChange(of: profile) {
            executableDraft = profile.executable
            argumentsDraft  = profile.arguments.joined(separator: "\n")
        }
        .fileImporter(
            isPresented            : $isExecutablePickerPresented,
            allowedContentTypes    : [.unixExecutable, .item],
            allowsMultipleSelection: false
        ) { result in
            if case .success(let urls) = result, let url = urls.first {
                executableDraft = url.path
            }
        }
    }

    private var hasExecutable: Bool {
        !executableDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// The profile with what is in the fields.
    private var draft: ProviderProfile {
        var draft = profile
        draft.executable = executableDraft
        draft.arguments  = argumentsDraft
            .split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        return draft
    }

    private func save() {
        onSave(draft)
    }
}
#endif
