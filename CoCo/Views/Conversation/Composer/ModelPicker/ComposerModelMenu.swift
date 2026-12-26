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

    /// Until there is a model the button goes by the provider alone.
    private var isWithoutModel: Bool {
        selection.model.isEmpty
    }

    private var accessibilityText: String {
        var parts = [selection.provider.title]
        if !isWithoutModel { parts.append(currentModel.shortTitle) }
        if !menuContent.efforts.isEmpty { parts.append(selection.effort.title(for: selection.provider)) }
        return parts.joined(separator: ", ")
    }

    var body: some View {
        let efforts = menuContent.efforts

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

                Text(isWithoutModel ? selection.provider.title : currentModel.shortTitle)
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
                ComposerBox.controlLight(isHovered: isHovered, isOpen: isBrowsing),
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
        .help(isWithoutModel ? selection.provider.title : currentModel.title)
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
                    var next = selection
                    next.effort = effort
                    onChoose(next)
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
