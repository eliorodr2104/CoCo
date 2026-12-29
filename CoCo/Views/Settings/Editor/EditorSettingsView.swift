#if os(macOS)
import SwiftUI

/// The font of all code, and how the editor shows and indents a file, under a sample that follows every change.
struct EditorSettingsView: View {

    let services: AppServices

    /// Of the whole pane.
    @State
    private var height: CGFloat = 0

    private let installedFonts = EditorFontFamily.allCases.filter(\.isInstalled)

    var body: some View {
        VStack(spacing: 0) {
            // It stays while the rows scroll, or what the last of them change would be out of sight.
            EditorPreviewCard(height: min(max(height * 0.4, 170), 340))
                .frame(maxWidth: SettingsRowMetrics.paneWidth)
                .padding(.horizontal, SettingsRowMetrics.paneMargin)
                .padding(.top, 16)
                .padding(.bottom, 4)

            SettingsPane {
                fontSection
                indentationSection
                displaySection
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

#Preview("Editor Settings · Dark") {
    EditorSettingsView(services: .makePreviewServices())
        .frame(width: 640, height: 720)
        .preferredColorScheme(.dark)
}

#Preview("Editor Settings · Light") {
    EditorSettingsView(services: .makePreviewServices())
        .frame(width: 640, height: 720)
        .preferredColorScheme(.light)
}
#endif
