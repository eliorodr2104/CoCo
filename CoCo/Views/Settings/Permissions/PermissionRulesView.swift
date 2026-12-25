#if os(macOS)
import SwiftUI

/// Section listing and revoking the saved, project-scoped permission rules (`COCO-006`).
struct PermissionRulesView: View {

    let services: AppServices

    @State
    private var rules: [ProviderPermissionRule] = []

    var body: some View {
        SettingsSection(title: "\(SettingsItem.savedRules.title) (\(rules.count))", item: .savedRules) {
            Button("Refresh") {
                Task { await reload() }
            }
        } content: {
            if rules.isEmpty {
                Text("No saved rules. CoCo asks in chat.")
                    .font(.system(size: 13))
                    .foregroundStyle(SettingsInk.quiet)
                    .settingsBlock()
            } else {
                ForEach(rules) { rule in
                    ruleRow(rule)
                }
            }
        }
        .task { await reload() }
    }

    private func ruleRow(_ rule: ProviderPermissionRule) -> some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text(rule.actionTitle)
                        .font(.system(size: 13))
                    StatusPill(title: rule.stateTitle, color: color(of: rule))
                }
                HStack(spacing: 0) {
                    Text("\(rule.projectName) · \(rule.provider.title) · ")
                        .layoutPriority(1)
                    Text(rule.shortTarget)
                        .truncationMode(.middle)
                }
                .font(.system(size: 11.5))
                .foregroundStyle(SettingsInk.quiet)
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .help(rule.fullText)
            .accessibilityElement(children: .combine)

            Button("Revoke", role: .destructive) {
                Task {
                    await services.permissionPolicy.revokeRule(id: rule.id)
                    await reload()
                }
            }
            .accessibilityLabel("Revoke \(rule.actionTitle)")
        }
        .settingsBlock()
    }

    private func color(of rule: ProviderPermissionRule) -> Color {
        guard rule.isFollowed else { return .secondary }

        return rule.decision == .allow ? .green : .red
    }

    private func reload() async {
        rules = await services.permissionPolicy.allRules()
    }
}

#Preview("Permission Rules · Dark") {
    SettingsPane {
        PermissionRulesView(services: .makePreviewServices())
    }
    .frame(width: 580, height: 260)
    .preferredColorScheme(.dark)
}
#endif
