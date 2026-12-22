#if os(macOS)
import SwiftUI

extension OnboardingProviderDetailView {

    /// The rest of the install step while a CLI can still be connected over ACP: the recommended way
    /// to use it. The primary `Connect` action lives in the footer, while CLI verification stays
    /// beside the folder icon above.
    func acpConnection(_ adapter: ACPAdapterRecommendation) -> some View {
        let isInstalled  = viewModel.installedACPAdapterPaths[provider] != nil
        let installState = viewModel.adapterStateByProvider[provider] ?? .idle

        return VStack(
            alignment: .leading,
            spacing  : 10
        ) {
            VStack(
                alignment: .leading,
                spacing  : 4
            ) {
                HStack(spacing: 6) {
                    Text("Connect with ACP")
                        .font(.headline)
                        .foregroundStyle(Color.primary)
                        .fixedSize()

                    StatusPill(title: "Recommended", color: .primary)

                    if installState == .installing {
                        ProgressView()
                            .controlSize(.small)
                            .padding(.leading, 4)
                    }
                }

                Text(adapter.summary)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if case .failed(let message) = installState {
                Label(message, systemImage: "xmark.circle.fill")
                    .font(.caption)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if !isInstalled {
                CodeBoxView(
                    code    : adapter.installCommand,
                    language: "bash",
                    title   : "Install ACP adapter",
                    onCopy  : { copy(adapter.installCommand) }
                )
            }

            if isACPNextStep {
                Text("Prefer the CLI? Click the shield button next to the folder icon above.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.top, 2)
        .confirmationDialog(
            "Install \(adapter.displayName)?",
            isPresented    : $viewModel.isACPInstallConfirmPresented,
            titleVisibility: .visible
        ) {
            Button("Install via npm") {
                Task { await viewModel.installAndSwitchToACPAdapter(for: provider) }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("CoCo will run:\n\(adapter.installCommand)")
        }
    }
}
#endif
