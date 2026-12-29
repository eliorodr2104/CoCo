#if os(macOS)
import SwiftUI

/// Where the server is.
struct APIProfileServerStep: View {

    let store: CLIProxyStore
    let state: ProviderStep.State

    @Binding
    var draft: APIProfileDraft

    var body: some View {
        APIProfileStepRow(number: 1, title: "Server", state: state) {
            EmptyView()
        } content: {
            ProviderTextField(
                title      : "Base URL",
                symbol     : "link",
                placeholder: store.kind.suggestedBaseURL.isEmpty ? "https://…" : store.kind.suggestedBaseURL,
                text       : $draft.address,
                error      : draft.problem?.localizedDescription,
                owner      : store.kind
            ) {
                ProviderIconButton(title: "Save Base URL", symbol: "checkmark", look: .prominent, action: save)
                    .disabled(!draft.canBeSaved(over: store.configuration))
            }
            .onSubmit(save)

            if let error = store.saveError {
                ProviderErrorText(message: error)
            }
        }
    }

    private func save() {
        // What is wrong with it is already shown under the field.
        guard draft.problem == nil else { return }

        try? store.setBaseURL(draft.address)
        draft = APIProfileDraft(of: store.kind, configuration: store.configuration)
    }
}
#endif
