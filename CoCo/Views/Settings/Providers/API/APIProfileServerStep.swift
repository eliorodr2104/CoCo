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
            HStack(alignment: .top, spacing: 10) {
                CoCoTextField(
                    title       : "Base URL",
                    placeholder : store.kind.suggestedBaseURL.isEmpty ? "https://…" : "e.g. \(store.kind.suggestedBaseURL)",
                    text        : $draft.address,
                    isMonospaced: true,
                    error       : draft.problem?.localizedDescription
                )
                .onSubmit(save)

                Button("Save", action: save)
                    .disabled(!draft.canBeSaved(over: store.configuration))
                    // Level with the box, under its title.
                    .padding(.top, 22)
            }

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
