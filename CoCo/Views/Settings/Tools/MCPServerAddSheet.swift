#if os(macOS)
import SwiftUI

/// Writes a new server. What is typed, secrets too, is gone with it.
struct MCPServerAddSheet: View {

    /// Says what is wrong; nil once it is added.
    let onAdd: (MCPServerForm) async -> String?

    @State
    private var form = MCPServerForm()

    @State
    private var error: String?

    var body: some View {
        MCPServerSheet(title: SettingsItem.addMCPServer.title, doneTitle: "Add Server", error: error) {
            error = await onAdd(form)
            return error == nil
        } fields: {
            MCPServerFormFields(form: $form)
        }
    }
}
#endif
