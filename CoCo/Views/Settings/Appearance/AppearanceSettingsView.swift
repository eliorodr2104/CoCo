#if os(macOS)
import SwiftUI

/// Light or dark, and the built-in `CoCoTheme` selector (`COCO-008`).
struct AppearanceSettingsView: View {

    let services: AppServices

    @State
    private var hoveredTheme: CoCoTheme?

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    var body: some View {
        SettingsPane {
            // What the card under it changes.
            SettingsChatSample(code: "Text(\"Hello, \\(name)!\")\n    .font(.title)")
                .padding(16)
                .overlay {
                    CoCoRadii.shape(CoCoRadii.codeBox)
                        .strokeBorder(Color.primary.opacity(0.14))
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Sample chat in the \(services.activeTheme.title) theme")

            SettingsSection(title: "Appearance", footer: services.activeTheme.subtitle) {
                SettingsRow(.appearanceMode) {
                    AppearanceModePicker(
                        title     : "Mode",
                        selection : services.appearanceChoice,
                        transition: services.appearanceTransition,
                        style     : .menu
                    ) { choice in
                        services.appearanceChoice = choice
                        services.applyAppearance()
                        services.persistDeviceAppearanceAndEditor()
                    }
                }

                BalancedCardGrid(
                    items         : CoCoTheme.allCases,
                    minColumnWidth: 140,
                    spacing       : 14,
                    defaultColumns: 3
                ) { theme in
                    themeCard(theme)
                }
                .settingsBlock()
                .settingsLanding(.theme, cornerRadius: CoCoRadii.control)
                .accessibilityElement(children: .contain)
                .accessibilityLabel(SettingsItem.theme.title)
            }
        }
    }

    /// A miniature transcript drawn with the theme's own asset colors.
    private func themeCard(_ theme: CoCoTheme) -> some View {
        let isSelected = services.activeTheme == theme
        let isLit = hoveredTheme == theme && !isSelected
        let accent = Color(theme.accentColorName)
        let shape = CoCoRadii.shape(CoCoRadii.codeBox)
        return Button {
            services.activeTheme = theme
            services.persistDeviceAppearanceAndEditor()
        } label: {
            VStack(spacing: 6) {
                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        Spacer()
                        Capsule()
                            .fill(Color(theme.bubbleColorName))
                            .frame(width: 44, height: 10)
                    }
                    Capsule()
                        .fill(Color.primary.opacity(0.36))
                        .frame(width: 60, height: 4)
                    Capsule()
                        .fill(Color.primary.opacity(0.20))
                        .frame(width: 38, height: 4)
                        .padding(.bottom, 3)

                    ThemeComposerSilhouette(theme: theme)
                }
                .padding(7)
                .background(Color(theme.groundColorName), in: shape)
                .overlay {
                    shape.strokeBorder(
                        isSelected ? accent : Color.primary.opacity(isLit ? 0.5 : 0.12),
                        lineWidth: isSelected ? 2 : isLit ? 1.5 : 1
                    )
                }

                Text(theme.title)
                    .font(.system(size: 11.5, weight: isSelected ? .semibold : .regular))
                    .foregroundStyle(isSelected || isLit ? Color.primary : SettingsInk.quiet)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isOver in
            if isOver {
                hoveredTheme = theme
            } else if hoveredTheme == theme {
                hoveredTheme = nil
            }
        }
        .animation(reducesMotion ? nil : .easeOut(duration: 0.12), value: isLit)
        .help(theme.subtitle)
        .accessibilityLabel("\(theme.title) theme")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

#Preview("Appearance Settings · Dark") {
    AppearanceSettingsView(services: .makePreviewServices())
        .frame(width: 640, height: 720)
        .preferredColorScheme(.dark)
}

#Preview("Appearance Settings · Light") {
    AppearanceSettingsView(services: .makePreviewServices())
        .frame(width: 640, height: 720)
        .preferredColorScheme(.light)
}
#endif
