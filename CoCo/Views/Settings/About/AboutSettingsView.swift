#if os(macOS)
import AppKit
import SwiftUI

/// Version, privacy summary, and support actions.
struct AboutSettingsView: View {

    let services: AppServices

    @State
    private var copiedNotice = false

    private var versionText: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "—"
        let build = info?["CFBundleVersion"] as? String ?? "—"
        return "Version \(version) (\(build))"
    }

    var body: some View {
        Form {
            Section {
                VStack(spacing: 8) {
                    CoCoAppMark(size: 72, color: Color(services.activeTheme.accentColorName))
                        .padding(.bottom, 6)
                    Text("CoCo")
                        .font(.title2.weight(.bold))
                    Text(versionText)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
            }

            Section {
                privacyRow("No telemetry", detail: "CoCo collects no analytics. Agents you run talk to their own providers.", symbol: "eye.slash")
                privacyRow("Secrets stay in Keychain", detail: "API keys and MCP secrets are never in CoCo’s saved files. Claude reads those of its MCP servers from a private temporary file, gone when the turn ends.", symbol: "key")
                privacyRow("Local settings", detail: "Saved atomically as JSON in Application Support.", symbol: "internaldrive")
            } header: {
                Text("Local-First Privacy")
            }

            Section("Support") {
                HStack {
                    Button(copiedNotice ? "Copied" : "Copy Sanitized Diagnostics") {
                        Task { await copyReport() }
                    }
                    Button("Set Up Agents…") {
                        services.isOnboardingPresented = true
                    }
                    Spacer()
                    Button("Reveal Data Folder", action: revealDataFolder)
                }
                .controlSize(.small)
            }
        }
        .formStyle(.grouped)
    }

    private func privacyRow(
        _ title: String,
        detail : String,
        symbol : String
    ) -> some View {
        Label {
            Text(title)
            Text(detail)
                .font(.caption)
                .foregroundStyle(.secondary)
        } icon: {
            Image(systemName: symbol)
                .foregroundStyle(.tint)
        }
    }

    private func copyReport() async {
        let report = await services.diagnostics.sanitizedReport()
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(report, forType: .string)
        copiedNotice = true
        try? await Task.sleep(for: .seconds(1.5))
        copiedNotice = false
    }

    private func revealDataFolder() {
        let marker = CoCoAppSupport.fileURL(named: "preferences.json")
        try? CoCoAppSupport.ensureParentDirectory(for: marker)
        NSWorkspace.shared.activateFileViewerSelecting([marker.deletingLastPathComponent()])
    }
}

#Preview("About Settings · Dark") {
    AboutSettingsView(services: .makePreviewServices())
        .frame(width: 580, height: 540)
        .preferredColorScheme(.dark)
}
#endif
