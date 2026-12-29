#if os(macOS)
import SwiftUI

/// The theme, light or dark, the font of all code, and how the editor shows, indents and opens a file
/// (`COCO-008`). The sample on top follows every change, and has the theme, the mode and the font in its own bar.
struct AppearanceSettingsView: View {

    let services: AppServices

    /// Of the whole pane.
    @State
    private var height: CGFloat = 0

    private let installedFonts = EditorFontFamily.allCases.filter(\.isInstalled)

    var body: some View {
        VStack(spacing: 0) {
            // It stays while the rows scroll, or what the last of them change would be out of sight.
            AppearancePreviewCard(services: services, height: min(max(height * 0.4, 170), 340))
                .frame(maxWidth: SettingsRowMetrics.paneWidth)
                .padding(.horizontal, SettingsRowMetrics.paneMargin)
                .padding(.top, 16)
                .padding(.bottom, 4)
                // Its open palette lies over the rows, for a click there to close it.
                .zIndex(1)

            SettingsPane {
                fontSection
                indentationSection
                displaySection
                filesSection
            }
        }
        .onGeometryChange(for: CGFloat.self, of: \.size.height) { height = $0 }
    }

    private var fontSection: some View {
        SettingsSection(
            title : "Font",
            footer: "Used in the editor, in chats and in command boxes. Ligatures join -> and != in fonts such as JetBrains Mono and Fira Code."
        ) {
            SettingsRow(.codeFont) {
                Picker(SettingsItem.codeFont.title, selection: font(\.activeEditorFontFamily)) {
                    ForEach(installedFonts, id: \.self) { Text($0.title).tag($0) }
                }
                .pickerStyle(.menu)
                .tint(.primary)
                .fixedSize()
            }
            SettingsRow(.codeSize) {
                SettingsStepper(
                    title: "Editor font size",
                    range: OnboardingViewModel.editorFontSizeRange,
                    value: font(\.activeEditorFontSize)
                )
            }
            SettingsRow(.codeLineSpacing) {
                Picker(SettingsItem.codeLineSpacing.title, selection: font(\.activeEditorLineSpacing)) {
                    ForEach(OnboardingViewModel.LineSpacing.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.menu)
                .tint(.primary)
                .fixedSize()
            }
            SettingsToggle(item: .ligatures, isOn: preference(\.usesLigatures))
        }
    }

    private var indentationSection: some View {
        SettingsSection(title: "Indentation", footer: "A file that is already indented goes on with its own steps.") {
            SettingsRow(.tabWidth) {
                Picker(SettingsItem.tabWidth.title, selection: preference(\.tabWidth)) {
                    ForEach(EditorPreferences.tabWidths, id: \.self) { Text("\($0) spaces").tag($0) }
                }
                .pickerStyle(.menu)
                .tint(.primary)
                .fixedSize()
            }
            SettingsToggle(item: .indentWithSpaces, isOn: preference(\.indentsWithSpaces))
        }
    }

    private var displaySection: some View {
        SettingsSection(
            title : "Display",
            footer: "Code previewed beside a chat never wraps. Invisibles mark spaces and tabs."
        ) {
            SettingsToggle(item: .softWrap, isOn: preference(\.wrapsLines))
            SettingsToggle(item: .lineNumbers, isOn: preference(\.showsLineNumbers))
            SettingsToggle(item: .invisibles, isOn: preference(\.showsInvisibles))
        }
    }

    private var filesSection: some View {
        SettingsSection(
            title : "Files",
            footer: "With a double click, one click opens a file in the current tab, unless that is pinned or unsaved. With a single click, every file you click in the sidebar gets its own tab."
        ) {
            SettingsRow(.openFiles) {
                Picker(SettingsItem.openFiles.title, selection: preference(\.opensTabsWithOneClick)) {
                    Text("Single click").tag(true)
                    Text("Double click").tag(false)
                }
                .pickerStyle(.menu)
                // The pane's switch style is not for the menu's items.
                .toggleStyle(.automatic)
                .tint(.primary)
                .fixedSize()
            }
        }
    }

    /// What onboarding sets too, written as soon as it changes.
    private func font<Value>(_ keyPath: ReferenceWritableKeyPath<AppServices, Value>) -> Binding<Value> {
        Binding(
            get: { services[keyPath: keyPath] },
            set: { newValue in
                services[keyPath: keyPath] = newValue
                services.persistDeviceAppearanceAndEditor()
            }
        )
    }

    private func preference<Value>(_ keyPath: WritableKeyPath<EditorPreferences, Value>) -> Binding<Value> {
        Binding(
            get: { services.appPreferences.editor[keyPath: keyPath] },
            set: { newValue in
                var updated = services.appPreferences
                updated.editor[keyPath: keyPath] = newValue
                services.saveAppPreferences(updated)
            }
        )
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
