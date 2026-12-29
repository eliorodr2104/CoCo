#if os(macOS)
import AppKit
import SwiftUI

/// Version, privacy summary, and support actions.
struct AboutSettingsView: View {

    let services: AppServices

    @State
    private var copiedNotice = false

    @State
    private var shownLicense: ThirdPartyLicense?

    private var versionText: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "Version \(version) (\(build))"
    }

    var body: some View {
        SettingsPane {
            VStack(spacing: 4) {
                Image(nsImage: NSApplication.shared.applicationIconImage)
                    .resizable()
                    .frame(width: 96, height: 96)
                    .padding(.bottom, 6)
                    .accessibilityHidden(true)
                Text("CoCo")
                    .font(.system(size: 24, weight: .bold))
                    .tracking(-0.4)
                Text(versionText)
                    .font(.system(size: 12).monospacedDigit())
                    .foregroundStyle(SettingsInk.quiet)
                    .textSelection(.enabled)
            }
            .frame(maxWidth: .infinity)
            .settingsLanding(.version, cornerRadius: CoCoRadii.codeBox)

            SettingsSection(
                title : SettingsItem.softwareUpdate.title,
                footer: services.updates.problem == nil ? "CoCo checks GitHub for a new version once a day." : nil
            ) {
                UpdateSettingsRow(model: services.updates)
            }

            SettingsSection(
                title : SettingsItem.privacy.title,
                footer: "Secrets are never in CoCo’s saved files. Agents talk to their own providers.",
                item  : .privacy
            ) {
                fact("Telemetry", "None")
                fact("API keys and MCP secrets", "Keychain")
                fact("Settings", "Application Support")
            }

            SettingsSection(
                title : SettingsItem.support.title,
                footer: "Diagnostics hold connection metadata only, to paste in a report.",
                item  : .support
            ) {
                SettingsRow("Sanitized diagnostics") {
                    Button(copiedNotice ? "Copied" : "Copy") {
                        Task { await copyReport() }
                    }
                    .accessibilityLabel(copiedNotice ? "Copied" : "Copy Sanitized Diagnostics")
                }
                SettingsRow(SettingsItem.guidedSetup.title) {
                    Button("Start") {
                        services.isOnboardingPresented = true
                    }
                    .accessibilityLabel("Start Guided Setup")
                }
                SettingsRow("Data folder") {
                    Button("Reveal in Finder", action: revealDataFolder)
                }
            }

            SettingsSection(title: "Open Source") {
                ForEach(ThirdPartyLicense.allCases) { package in
                    licenseRow(package)
                }
            }
        }
        .sheet(item: $shownLicense) { package in
            ThirdPartyLicenseSheet(package: package)
        }
    }

    private func licenseRow(_ package: ThirdPartyLicense) -> some View {
        SettingsRow(package.rawValue) {
            HStack(spacing: 8) {
                quiet(package.license)
                if let destination = package.repository {
                    Link("GitHub", destination: destination)
                        .accessibilityLabel("\(package.rawValue) on GitHub")
                }
                Button("View License") { shownLicense = package }
                    .accessibilityLabel("View \(package.rawValue) License")
            }
            // The row's name gives way, not the license or its buttons.
            .fixedSize()
        }
    }

    /// How it is, with nothing to choose.
    private func fact(
        _ title: String,
        _ value: String
    ) -> some View {
        SettingsRow(title) {
            quiet(value)
        }
        .accessibilityElement(children: .combine)
    }

    private func quiet(_ words: String) -> some View {
        Text(words)
            .font(.system(size: 12.5))
            .foregroundStyle(SettingsInk.quiet)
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
