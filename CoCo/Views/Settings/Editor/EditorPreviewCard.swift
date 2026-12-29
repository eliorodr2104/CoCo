#if os(macOS)
import SwiftUI

/// Some code as the editor shows it, or as a chat does, with the settings of both as they are now.
///
/// The editor in it is the real one. The theme it is in, and light or dark, can be changed right here to see the font on
/// each. That is for the card alone, and gone with it.
struct EditorPreviewCard: View {

    enum Place: String, CaseIterable {
        case editor = "Editor"
        case chat   = "Chat"
    }

    /// Of the code, without the controls over it.
    let height: CGFloat

    @State
    private var place = Place.editor

    /// None as long as they are the app's own.
    @State
    private var ownTheme: CoCoTheme?

    @State
    private var ownColorScheme: ColorScheme?

    /// It is made anew for another step of indentation, which its text has.
    @State
    private var document: EditorDocument?

    @Environment(\.cocoTheme)
    private var appTheme

    @Environment(\.colorScheme)
    private var appColorScheme

    @Environment(\.editorPreferences)
    private var preferences

    private var theme      : CoCoTheme { ownTheme ?? appTheme }
    private var colorScheme: ColorScheme { ownColorScheme ?? appColorScheme }

    var body: some View {
        let shape = CoCoRadii.shape(CoCoRadii.codeBox)

        VStack(alignment: .leading, spacing: 6) {
            VStack(spacing: 0) {
                controls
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
            .environment(\.cocoTheme, theme)
            .environment(\.colorScheme, colorScheme)

            Text("The theme and light or dark up here are only for this preview.")
                .font(.system(size: 11))
                .foregroundStyle(SettingsInk.quiet)
                .padding(.horizontal, SettingsRowMetrics.inset)
        }
        .onChange(of: preferences.step, initial: true) {
            document = EditorDocument(sample: EditorSample.code(indentedBy: preferences.step), named: EditorSample.name)
        }
    }

    private var controls: some View {
        HStack(spacing: 10) {
            SettingsSegmented(
                title    : "Preview",
                values   : Place.allCases,
                label    : \.rawValue,
                selection: $place
            )
            Spacer(minLength: 8)
            themeMenu
            SettingsSegmented(
                title    : "Preview appearance",
                values   : [ColorScheme.light, .dark],
                label    : { $0 == .dark ? "Dark" : "Light" },
                selection: Binding(
                    get: { colorScheme },
                    set: { ownColorScheme = $0 == appColorScheme ? nil : $0 }
                )
            )
        }
        .padding(8)
        // Its own shape: clipped along with the card, a plain color gets round corners at the bottom too.
        .background(
            Color(theme.surfaceColorName),
            in: UnevenRoundedRectangle(topLeadingRadius: CoCoRadii.codeBox, topTrailingRadius: CoCoRadii.codeBox)
        )
    }

    private var themeMenu: some View {
        Menu {
            Picker(
                "Preview theme",
                selection: Binding(
                    get: { theme },
                    set: { ownTheme = $0 == appTheme ? nil : $0 }
                )
            ) {
                ForEach(CoCoTheme.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.inline)
            .labelsHidden()
        } label: {
            HStack(spacing: 6) {
                Circle()
                    .fill(Color(theme.accentColorName))
                    .frame(width: 8, height: 8)
                Text(theme.title)
                    .font(.system(size: 12))
                    .foregroundStyle(.primary)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 8, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 10)
            .frame(height: 24)
            .background(Color.primary.opacity(SettingsInk.track), in: Capsule())
            .contentShape(Capsule())
        }
        .menuStyle(.button)
        .buttonStyle(SteadyButtonStyle())
        .menuIndicator(.hidden)
        // A switch style from around it, as in Settings, would leave the menu's items blank.
        .toggleStyle(.automatic)
        .fixedSize()
        .help("Theme of this preview")
        .accessibilityLabel("Preview theme")
        .accessibilityValue(theme.title)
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
                    SettingsChatSample(code: EditorSample.code(indentedBy: preferences.step))
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(16)
                }
            }
            .clipped()
            // Whatever of it there is no room for ends in the ground, and not in the middle of a line.
            .mask {
                VStack(spacing: 0) {
                    Color.black
                    LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom)
                        .frame(height: 28)
                }
            }
            // Only to be looked at: the pane is to scroll with the pointer over it too.
            .allowsHitTesting(false)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Sample code in the \(place == .editor ? "editor" : "chat"), \(theme.title) theme")
    }
}
#endif
