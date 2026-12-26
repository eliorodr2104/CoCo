#if os(macOS)
import SwiftUI
import UniformTypeIdentifiers

/// What a provider is started with, to change by hand.
struct ProviderLaunchProfile: View {

    let services: AppServices
    let profile : ProviderProfile
    /// Reads everything again.
    let onChange: () async -> Void

    @State
    private var executableDraft = ""

    @State
    private var argumentsDraft = ""

    @State
    private var environmentDraft = ""

    @State
    private var errorMessage: String?

    @State
    private var isExecutablePickerPresented = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .bottom, spacing: 10) {
                CoCoTextField(title: "Executable", placeholder: "Name or path", text: $executableDraft, isMonospaced: true)
                Button("Choose…") {
                    isExecutablePickerPresented = true
                }
                .padding(.bottom, 3)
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

            VStack(alignment: .leading, spacing: 6) {
                Text("Environment variables (KEY=VALUE, one per line)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                TextEditor(text: $environmentDraft)
                    .font(.system(size: 12, design: .monospaced))
                    .scrollContentBackground(.hidden)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 8)
                    .frame(height: 64)
                    .background(Color.primary.opacity(SettingsInk.field), in: CoCoRadii.shape(CoCoRadii.control))
                    .overlay {
                        CoCoRadii.shape(CoCoRadii.control)
                            .strokeBorder(Color.primary.opacity(0.16))
                            .allowsHitTesting(false)
                    }
                    .accessibilityLabel("Environment variables, KEY=VALUE one per line")
            }

            if let errorMessage {
                ProviderErrorText(message: errorMessage)
            }

            HStack(spacing: 8) {
                Button("Save Override") {
                    Task { await save() }
                }
                Button("Reset Default") {
                    Task { await reset() }
                }
                Spacer(minLength: 8)
                Text("Used from the next connection.")
                    .font(.system(size: 11))
                    .foregroundStyle(SettingsInk.quiet)
                    .help("Overrides are saved locally in Application Support. Answers under way finish with the earlier settings.")
            }
        }
        .onChange(of: profile, initial: true) {
            executableDraft  = profile.executable
            argumentsDraft   = profile.arguments.joined(separator: "\n")
            environmentDraft = profile.environment
                .sorted { $0.key < $1.key }
                .map { "\($0.key)=\($0.value)" }
                .joined(separator: "\n")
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

    private func save() async {
        var updated = profile
        updated.executable = executableDraft
        updated.arguments = argumentsDraft
            .split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        var env: [String: String] = [:]
        for line in environmentDraft.split(whereSeparator: \.isNewline) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty, let eq = trimmed.firstIndex(of: "=") else { continue }
            let key = trimmed[..<eq].trimmingCharacters(in: .whitespaces)
            guard !key.isEmpty else { continue }
            env[key] = String(trimmed[trimmed.index(after: eq)...])
        }
        updated.environment = env
        do {
            try await services.acpRegistry.setProfile(updated)
            errorMessage = nil
            await onChange()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func reset() async {
        await services.acpRegistry.resetProfile(for: profile.provider)
        errorMessage = nil
        await onChange()
    }
}
#endif
