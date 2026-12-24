#if os(macOS)
import SwiftUI

/// What there is to write of a new server.
struct MCPServerFormFields: View {

    @Binding
    var form: MCPServerForm

    var body: some View {
        SettingsSegmented(
            title    : "Transport",
            values   : MCPServerForm.Kind.allCases,
            label    : \.rawValue,
            selection: $form.kind
        )

        CoCoTextField(title: "Name", placeholder: "My server", text: $form.name)

        switch form.kind {
        case .stdio:
            CoCoTextField(title: "Command", placeholder: "npx", text: $form.command, isMonospaced: true)
            CoCoTextField(
                title       : "Arguments (quote the ones with spaces)",
                placeholder : "-y @playwright/mcp",
                text        : $form.arguments,
                isMonospaced: true
            )
            ForEach($form.variables) { variable in
                variableRow(variable)
            }
            Button("Add Environment Variable") {
                form.variables.append(MCPServerForm.Variable())
            }
        case .http, .sse:
            CoCoTextField(title: "Endpoint URL", placeholder: "https://…", text: $form.url, isMonospaced: true)
            HStack(alignment: .top, spacing: 12) {
                CoCoTextField(title: "Secret header name", placeholder: "Authorization", text: $form.headerName, isMonospaced: true)
                    .frame(maxWidth: 180)
                CoCoAPIKeyField(title: "Secret value (stored in Keychain)", placeholder: "Bearer …", key: $form.headerValue)
            }
        }
    }

    private func variableRow(_ variable: Binding<MCPServerForm.Variable>) -> some View {
        HStack(alignment: .bottom, spacing: 12) {
            CoCoTextField(title: "Variable", placeholder: "API_KEY", text: variable.name, isMonospaced: true)
                .frame(maxWidth: 180)
            CoCoAPIKeyField(title: "Value", placeholder: "Stored in Keychain", key: variable.value)
            Button("Remove variable \(variable.wrappedValue.name)", systemImage: "minus.circle") {
                form.variables.removeAll { $0.id == variable.wrappedValue.id }
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.plain)
            .foregroundStyle(SettingsInk.quiet)
            .frame(height: 32)
            .help("Remove this variable")
        }
    }
}
#endif
