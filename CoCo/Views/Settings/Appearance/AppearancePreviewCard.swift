#if os(macOS)
import SwiftUI

/// Some code as the editor shows it, or as a chat does, with the settings of both as they are now.
///
/// The editor in it is the real one. The font, light or dark, and the theme are set in the bar over it, for all of CoCo:
/// it is the only place in Settings that has the last two.
struct AppearancePreviewCard: View {

    enum Place: String, CaseIterable {
        case editor = "Editor"
        case chat   = "Chat"
    }

    private static let barPadding: CGFloat = 8

    let services: AppServices

    /// Of the sample, without the bar over it.
    let height: CGFloat

    @State
    private var place = Place.editor

    /// It is made anew for another step of indentation, which its text has.
    @State
    private var document: EditorDocument?

    @Environment(\.cocoTheme)
    private var theme

    @Environment(\.editorPreferences)
    private var preferences

    private let installedFonts = EditorFontFamily.allCases.filter(\.isInstalled)

    var body: some View {
        let shape = CoCoRadii.shape(CoCoRadii.codeBox)

        VStack(alignment: .leading, spacing: 6) {
            VStack(spacing: 0) {
                bar
                Rectangle()
                    .fill(Color.primary.opacity(SettingsInk.hairline))
                    .frame(height: 1)
                sample
            }
            .background(Color(theme.groundColorName), in: shape)
            .clipShape(shape)
            .overlay {
                shape
                    .strokeBorder(Color.primary.opacity(0.14))
                    .allowsHitTesting(false)
            }
            // Over the card and not in it, which would cut the open palette off.
            .overlay(alignment: .topTrailing) {
                ThemePalette(selection: theme, onSelect: choose)
                    .padding(Self.barPadding)
            }

            Text("The font, mode and theme up here are for all of CoCo.")
                .font(.system(size: 11))
                .foregroundStyle(SettingsInk.quiet)
                .padding(.horizontal, SettingsRowMetrics.inset)
        }
        .onChange(of: preferences.step, initial: true) {
            document = EditorDocument(sample: EditorSample.code(indentedBy: preferences.step), named: EditorSample.name)
        }
    }

    private var bar: some View {
        HStack(spacing: 8) {
            SettingsSegmented(
                title    : "Preview",
                values   : Place.allCases,
                label    : \.rawValue,
                selection: $place
            )
            Spacer(minLength: 8)
            OnboardingFontMenu(
                families : installedFonts,
                selection: Binding(
                    get: { services.activeEditorFontFamily },
                    set: { family in
                        services.activeEditorFontFamily = family
                        services.persistDeviceAppearanceAndEditor()
                    }
                )
            )
            .help("Font of all code")
            AppearanceModePicker(
                title     : SettingsItem.appearanceMode.title,
                selection : services.appearanceChoice,
                transition: services.appearanceTransition
            ) { choice in
                services.appearanceChoice = choice
                services.applyAppearance()
                services.persistDeviceAppearanceAndEditor()
            }
            .help("Light or dark")
            .settingsLanding(.appearanceMode, cornerRadius: CoCoRadii.mini)
            // Where the palette is while it is closed.
            Color.clear
                .frame(width: ThemePalette.closedSize, height: ThemePalette.closedSize)
                .settingsLanding(.theme, cornerRadius: ThemePalette.closedSize / 2)
        }
        .padding(Self.barPadding)
        // Its own shape: clipped along with the card, a plain color gets round corners at the bottom too.
        .background(
            Color(theme.surfaceColorName),
            in: UnevenRoundedRectangle(topLeadingRadius: CoCoRadii.codeBox, topTrailingRadius: CoCoRadii.codeBox)
        )
    }

    private var sample: some View {
        Color.clear
            .frame(height: height)
            .overlay(alignment: .top) {
                switch place {
                case .editor:
                    if let document {
                        CodeEditor(document: document)
                            .id(document.id)
                    }
                case .chat:
                    SettingsChatSample(code: EditorSample.reply(indentedBy: preferences.step))
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(16)
                        // In the middle as long as there is room for all of it, else from its start.
                        .frame(minHeight: height)
                }
            }
            .clipped()
            // Whatever of it there is no room for ends in the ground, and not in the middle of a line.
            .mask {
                VStack(spacing: 0) {
                    Color.black
                    LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom)
                        .frame(height: 16)
                }
            }
            // Only to be looked at: the pane is to scroll with the pointer over it too.
            .allowsHitTesting(false)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Sample code in the \(place == .editor ? "editor" : "chat"), \(theme.title) theme")
    }

    /// The new colors open out of `frame`, where the theme was chosen.
    private func choose(_ theme: CoCoTheme, from frame: CGRect) {
        services.appearanceTransition.run(from: AppearanceTransition.origin(of: frame), changing: .theme) {
            services.activeTheme = theme
            services.persistDeviceAppearanceAndEditor()
        }
    }
}
#endif
