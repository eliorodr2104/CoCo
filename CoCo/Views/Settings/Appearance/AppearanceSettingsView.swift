#if os(macOS)
import SwiftUI

/// Appearance mode, built-in `CoCoTheme` selector, and editor font controls (`COCO-008`).
struct AppearanceSettingsView: View {

    @Bindable
    var services: AppServices

    @State
    private var fontSizeDraft = ""

    @FocusState
    private var isFontSizeFocused: Bool

    private let installedFonts = EditorFontFamily.allCases.filter(\.isInstalled)

    var body: some View {
        Form {
            Section {
                AppearanceModePicker(
                    title     : "Mode",
                    selection : services.appearanceChoice,
                    transition: services.appearanceTransition,
                    style     : .segmented
                ) { choice in
                    services.appearanceChoice = choice
                    services.applyAppearance()
                    services.persistDeviceAppearanceAndEditor()
                }

                VStack(alignment: .leading, spacing: 10) {
                    Text("Theme")
                    BalancedCardGrid(
                        items         : CoCoTheme.allCases,
                        minColumnWidth: 140,
                        spacing       : 12,
                        defaultColumns: 3
                    ) { theme in
                        themeCard(theme)
                    }
                }
                .padding(.vertical, 4)
            } header: {
                Text("Appearance")
            } footer: {
                Text(services.activeTheme.subtitle)
            }

            Section {
                LabeledContent("Font family") {
                    Picker("Font family", selection: Binding(
                        get: { services.activeEditorFontFamily },
                        set: { newValue in
                            services.activeEditorFontFamily = newValue
                            services.persistDeviceAppearanceAndEditor()
                        }
                    )) {
                        ForEach(installedFonts) { family in
                            Text(family.title).tag(family)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .tint(.primary)
                    .frame(width: 170)
                }

                LabeledContent("Size") {
                    HStack(spacing: 6) {
                        TextField("Size", text: $fontSizeDraft)
                            .labelsHidden()
                            .textFieldStyle(.roundedBorder)
                            .font(.callout.monospacedDigit())
                            .multilineTextAlignment(.trailing)
                            .frame(width: 48)
                            .focused($isFontSizeFocused)
                            .onChange(of: fontSizeDraft) { _, newValue in
                                if let parsed = Int(newValue.trimmingCharacters(in: .whitespaces)),
                                   OnboardingViewModel.editorFontSizeRange.contains(parsed) {
                                    services.activeEditorFontSize = parsed
                                    services.persistDeviceAppearanceAndEditor()
                                }
                            }
                            .onSubmit(commitFontSizeDraft)
                            .onChange(of: isFontSizeFocused) { _, focused in
                                if !focused { commitFontSizeDraft() }
                            }

                        Text("pt")
                            .font(.callout)
                            .foregroundStyle(.secondary)

                        Stepper(
                            "Editor font size",
                            value: Binding(
                                get: { services.activeEditorFontSize },
                                set: { newValue in
                                    services.activeEditorFontSize = newValue
                                    services.persistDeviceAppearanceAndEditor()
                                }
                            ),
                            in: OnboardingViewModel.editorFontSizeRange
                        )
                        .labelsHidden()
                    }
                }

                LabeledContent("Line spacing") {
                    Picker("Line spacing", selection: Binding(
                        get: { services.activeEditorLineSpacing },
                        set: { newValue in
                            services.activeEditorLineSpacing = newValue
                            services.persistDeviceAppearanceAndEditor()
                        }
                    )) {
                        ForEach(OnboardingViewModel.LineSpacing.allCases) { spacing in
                            Text(spacing.title).tag(spacing)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .tint(.primary)
                    .frame(width: 150)
                }
            } header: {
                Text("Editor Font")
            } footer: {
                Text("Applies to code blocks in the transcript and embedded command boxes.")
            }

            Section("Preview") {
                CodeBoxView(
                    code    : "func greet(name: String) -> String {\n    \"Hello, \\(name)!\"\n}",
                    language: "swift",
                    title   : "Example",
                    onCopy  : {}
                )
                .environment(\.cocoTheme, services.activeTheme)
                .environment(
                    \.editorTypography,
                    EditorTypography(
                        family     : services.activeEditorFontFamily,
                        size       : services.activeEditorFontSize,
                        lineSpacing: services.activeEditorLineSpacingPts
                    )
                )
                .padding(.vertical, 4)
            }
        }
        .formStyle(.grouped)
        .onAppear {
            fontSizeDraft = String(services.activeEditorFontSize)
        }
        .onChange(of: services.activeEditorFontSize) { _, newValue in
            let text = String(newValue)
            if fontSizeDraft != text {
                fontSizeDraft = text
            }
        }
    }

    /// A miniature transcript drawn with the theme's own asset colors.
    private func themeCard(_ theme: CoCoTheme) -> some View {
        let isSelected = services.activeTheme == theme
        let accent = Color(theme.accentColorName)
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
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
                        isSelected ? accent : Color.primary.opacity(0.12),
                        lineWidth: isSelected ? 2 : 1
                    )
                }

                Text(theme.title)
                    .font(.caption.weight(isSelected ? .semibold : .regular))
                    .foregroundStyle(isSelected ? .primary : .secondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(theme.subtitle)
        .accessibilityLabel("\(theme.title) theme")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func commitFontSizeDraft() {
        let range = OnboardingViewModel.editorFontSizeRange
        if let parsed = Int(fontSizeDraft.trimmingCharacters(in: .whitespaces)) {
            let clamped = min(max(parsed, range.lowerBound), range.upperBound)
            services.activeEditorFontSize = clamped
            fontSizeDraft = String(clamped)
            services.persistDeviceAppearanceAndEditor()
        } else {
            fontSizeDraft = String(services.activeEditorFontSize)
        }
    }
}

#Preview("Appearance Settings · Dark") {
    AppearanceSettingsView(services: .makePreviewServices())
        .frame(width: 580, height: 620)
        .preferredColorScheme(.dark)
}

#Preview("Appearance Settings · Light") {
    AppearanceSettingsView(services: .makePreviewServices())
        .frame(width: 580, height: 620)
        .preferredColorScheme(.light)
}
#endif
