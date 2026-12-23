#if os(macOS)
import SwiftUI

/// ComposerModelMenu renders the unified model control inside `ComposerBox` showing the provider
/// icon, model short name, and reasoning effort as a single selectable button.
struct ComposerModelMenu: View {

    let selection       : ModelSelection
    let offeredProviders: [ModelProvider]
    let catalogues      : [ModelProvider: [ModelInfo]]
    let isEnabled       : Bool
    let onChoose        : (ModelSelection) -> Void

    @Binding
    var isBrowsing: Bool

    /// Told where the button is, in global space. Not a binding, which the composer would be made again for each
    /// time the button moves.
    let onPlace: (CGRect) -> Void

    @State
    private var isHovered: Bool = false

    private var menuContent: ComposerModelChoice.Menu {
        ComposerModelChoice.menu(
            for      : selection,
            offered  : offeredProviders,
            catalogue: { provider in
                catalogues[provider]
            }
        )
    }

    private var currentModel: ModelInfo {
        catalogues[selection.provider]?.first { $0.id == selection.model }
            ?? ModelInfo(
                id     : selection.model,
                efforts: ModelSelection.supportedEfforts(
                    provider: selection.provider,
                    model   : selection.model
                )
            )
    }

    private var accessibilityText: String {
        let efforts = menuContent.efforts
        guard !efforts.isEmpty else {
            return "\(selection.provider.title), \(currentModel.shortTitle)"
        }
        let effortTitle = selection.effort.title(for: selection.provider)
        return "\(selection.provider.title), \(currentModel.shortTitle), \(effortTitle)"
    }

    var body: some View {
        let efforts = menuContent.efforts
        let isLit   = isHovered || isBrowsing

        Button {
            isBrowsing.toggle()
        } label: {
            HStack(spacing: 6) {
                ProviderIcon(
                    provider: selection.provider,
                    size    : 13,
                    weight  : .medium
                )
                .foregroundStyle(.primary)

                Text(currentModel.shortTitle)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .foregroundStyle(.primary)

                if !efforts.isEmpty {
                    Text(selection.effort.title(for: selection.provider))
                        .lineLimit(1)
                        .foregroundStyle(Color(ComposerBox.quietLabel))
                }
            }
            .font(.callout)
            .padding(
                .horizontal,
                8
            )
            .frame(height: ComposerBox.controlHeight)
            .background(
                .secondary.opacity(isLit ? 0.16 : 0),
                in: ComposerBox.controlShape
            )
            .contentShape(ComposerBox.controlShape)
        }
        .buttonStyle(.plain)
        .opacity(isEnabled ? 1 : 0.5)
        .fixedSize()
        .disabled(!isEnabled)
        .onHover { hovering in
            isHovered = hovering
        }
        .onGeometryChange(for: CGRect.self) { proxy in
            proxy.frame(in: .global)
        } action: { frame in
            onPlace(frame)
        }
        .contextMenu {
            if !efforts.isEmpty {
                effortMenuItems(efforts)
            }
        }
        .help(currentModel.title)
        .accessibilityLabel(accessibilityText)
        .accessibilityHint("Shows available models and providers")
        .onChange(of: isEnabled) {
            if !isEnabled {
                isBrowsing = false
            }
        }
    }

    @ViewBuilder
    private func effortMenuItems(_ efforts: [ReasoningEffort]) -> some View {
        Picker(
            "Effort",
            selection: Binding(
                get: { selection.effort },
                set: { effort in
                    onChoose(
                        ModelSelection(
                            provider: selection.provider,
                            model   : selection.model,
                            effort  : effort
                        )
                    )
                }
            )
        ) {
            ForEach(efforts, id: \.self) { effort in
                Text(effort.title(for: selection.provider))
                    .tag(effort)
            }
        }
        .pickerStyle(.inline)
    }
}
#endif
