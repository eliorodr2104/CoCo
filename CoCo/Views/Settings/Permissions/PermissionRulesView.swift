#if os(macOS)
import SwiftUI

/// Form section listing and revoking the saved, project-scoped permission rules (`COCO-006`).
struct PermissionRulesView: View {

    let services: AppServices

    @State
    private var rules: [ACPPermissionRule] = []

    var body: some View {
        Section {
            if rules.isEmpty {
                Text("No saved rules. CoCo asks in chat.")
                    .foregroundStyle(.secondary)
            } else {
                ForEach(rules) { rule in
                    ruleRow(rule)
                }
            }
        } header: {
            HStack {
                Text("Saved Project Rules (\(rules.count))")
                Spacer()
                Button("Refresh") {
                    Task { await reload() }
                }
                .controlSize(.small)
            }
            // On the header: a modifier on the Section would run once per row.
            .task { await reload() }
        }
    }

    private func ruleRow(_ rule: ACPPermissionRule) -> some View {
        HStack(spacing: 10) {
            Image(systemName: rule.decision == .allow ? "checkmark.shield" : "xmark.shield")
                .foregroundStyle(rule.decision == .allow ? .green : .red)
            VStack(alignment: .leading, spacing: 2) {
                Text(rule.matchTitle)
                    .font(.system(.callout, design: .monospaced))
                    .lineLimit(1)
                Text(targetText(of: rule))
                    .font(.system(.caption, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .truncationMode(.middle)
                    .help(targetText(of: rule))
                Text("\(rule.provider.title) · \(rule.projectPath)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer()
            StatusPill(
                title: rule.decision == .allow ? "Allow" : "Deny",
                color: rule.decision == .allow ? .green : .red
            )
            Button("Revoke") {
                Task {
                    await services.permissionPolicy.revokeRule(id: rule.id)
                    await reload()
                }
            }
            .controlSize(.small)
        }
    }

    private func targetText(of rule: ACPPermissionRule) -> String {
        guard rule.targets.isEmpty else { return rule.targets.joined(separator: ", ") }

        return rule.decision == .allow ? "Saved without a target: CoCo asks again" : "Any target"
    }

    private func reload() async {
        rules = await services.permissionPolicy.allRules()
    }
}

#Preview("Permission Rules · Dark") {
    Form {
        PermissionRulesView(services: .makePreviewServices())
    }
    .formStyle(.grouped)
    .frame(width: 580, height: 260)
    .preferredColorScheme(.dark)
}
#endif
