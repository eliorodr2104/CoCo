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
        let version = info?["CFBundleShortVersionString"] as? String ?? "—"
        let build = info?["CFBundleVersion"] as? String ?? "—"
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

            SettingsSection(title: SettingsItem.softwareUpdate.title) {
                UpdateSettingsRow(model: services.updates)
            }

            SettingsSection(title: SettingsItem.privacy.title, item: .privacy) {
                privacyRow("No telemetry", detail: "CoCo collects no analytics. Agents you run talk to their own providers.", symbol: "eye.slash")
                privacyRow("Secrets stay in Keychain", detail: "API keys and MCP secrets are never in CoCo’s saved files.", symbol: "key")
                privacyRow("Local settings", detail: "Saved atomically as JSON in Application Support.", symbol: "internaldrive")
            }

            SettingsSection(title: SettingsItem.support.title, item: .support) {
                SettingsRow("Sanitized diagnostics", detail: "Connection metadata only, to paste in a report.") {
                    Button(copiedNotice ? "Copied" : "Copy") {
                        Task { await copyReport() }
                    }
                    .accessibilityLabel(copiedNotice ? "Copied" : "Copy Sanitized Diagnostics")
                }
                SettingsRow(SettingsItem.guidedSetup.title) {
                    Button("Set Up Agents…") {
                        services.isOnboardingPresented = true
                    }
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
        SettingsRow(package.rawValue, detail: package.license) {
            HStack(spacing: 8) {
                if let destination = package.repository {
                    Link("GitHub", destination: destination)
                        .accessibilityLabel("\(package.rawValue) on GitHub")
                }
                Button("View License") { shownLicense = package }
                    .accessibilityLabel("View \(package.rawValue) License")
            }
        }
    }

    private func privacyRow(
        _ title: String,
        detail : String,
        symbol : String
    ) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 11) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(SettingsInk.quiet)
                .frame(width: 18)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 13))
                Text(detail)
                    .font(.system(size: 11.5))
                    .foregroundStyle(SettingsInk.quiet)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .settingsBlock()
        .accessibilityElement(children: .combine)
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
