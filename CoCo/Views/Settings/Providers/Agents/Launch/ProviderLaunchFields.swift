#if os(macOS)
import SwiftUI
import UniformTypeIdentifiers

/// The fields to change how an agent is started.
struct ProviderLaunchFields: View {

    @Binding
    var draft: ProviderLaunchDraft

    @State
    private var isPicking = false

    @FocusState
    private var isWritingArguments: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            ProviderTextField(
                title      : "Executable",
                symbol     : "terminal",
                placeholder: "Name or path",
                text       : $draft.executable,
                error      : draft.hasExecutable ? nil : "Enter a name or a path."
            ) {
                ProviderIconButton(title: "Choose Executable…", symbol: "folder", look: .inset) { isPicking = true }
            }

            ProviderField(title: "Arguments, one per line", symbol: "list.bullet", isFocused: $isWritingArguments) {
                TextEditor(text: $draft.arguments)
                    .font(.system(size: 12.5, design: .monospaced))
                    .scrollContentBackground(.hidden)
                    .focused($isWritingArguments)
                    // Its text starts further in than a field's.
                    .padding(.leading, -5)
                    .padding(.vertical, 11)
                    .frame(height: 92)
                    .accessibilityLabel("Arguments, one per line")
            } accessory: {
                EmptyView()
            }

            Label("Used from the next connection", systemImage: "clock.arrow.circlepath")
                .font(.system(size: 11))
                .foregroundStyle(SettingsInk.quiet)
                .help("Kept on this Mac, in Application Support. Answers under way finish with the earlier settings.")
        }
        .fileImporter(
            isPresented            : $isPicking,
            allowedContentTypes    : [.unixExecutable, .item],
            allowsMultipleSelection: false
        ) { result in
            if case .success(let urls) = result, let url = urls.first {
                draft.executable = url.path
            }
        }
    }
}
#endif
