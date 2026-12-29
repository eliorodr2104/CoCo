#if os(macOS)
import SwiftUI

/// Final onboarding stage: a live preview beside every choice that changes it, both as tall as the
/// window allows, so nothing has to be scrolled to see its effect (`COCO-007`).
struct OnboardingThemeView: View {

    @Bindable
    var viewModel: OnboardingViewModel

    let isWide: Bool
    let onBack: () -> Void

    @Environment(\.colorScheme)
    private var systemColorScheme

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    @State
    private var fontSizeDraft = ""

    @FocusState
    private var isFontSizeFocused: Bool

    private var effectiveIsDark: Bool {
        switch viewModel.appearanceChoice {
        case .dark:   true
        case .light:  false
        case .system: systemColorScheme == .dark
        }
    }

    private let installedFonts = EditorFontFamily.allCases.filter(\.isInstalled)

    var body: some View {
        OnboardingStageScaffold(
            title   : "Make CoCo yours",
            subtitle: "Pick an appearance, a theme and the font your code is set in.",
            backHelp: "Back to workspace and tools",
            onBack  : onBack
        ) { height in
            let isRoomy = OnboardingLayout.isRoomy(height)

            OnboardingFillLayout(minHeight: height) {
                HStack(
                    alignment: .top,
                    spacing  : 24
                ) {
                    OnboardingThemePreview(viewModel: viewModel)
                    .environment(\.colorScheme, effectiveIsDark ? .dark : .light)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                    VStack(spacing: 20) {
                        appearanceSection(isRoomy: isRoomy)
                        editorSection
                    }
                    .frame(width: isWide ? 416 : 296)
                }
            }
        }
        .onAppear {
            fontSizeDraft = String(viewModel.editorFontSize)
        }
        .onChange(of: viewModel.editorFontSize) { _, newValue in
            let text = String(newValue)
            if fontSizeDraft != text {
                fontSizeDraft = text
            }
        }
    }

    // MARK: - Sections

    private func appearanceSection(isRoomy: Bool) -> some View {
        OnboardingSection(
            title      : "Appearance",
            fillsHeight: true
        ) {
            settingRow("Mode") {
                AppearanceModePicker(
                    title     : "Appearance mode",
                    selection : viewModel.appearanceChoice,
                    transition: viewModel.services.appearanceTransition,
                    style     : .menu
                ) { choice in
                    viewModel.appearanceChoice = choice
                }
            }

            Divider()

            themeGrid(columns: isRoomy ? 2 : 3)
                .padding(12)
        }
    }

    /// The swatches take the height left over, so this card ends the column level with the preview.
    private func themeGrid(columns: Int) -> some View {
        let themes = CoCoTheme.allCases

        return VStack(spacing: 8) {
            ForEach(Array(stride(from: 0, to: themes.count, by: columns)), id: \.self) { start in
                HStack(spacing: 8) {
                    ForEach(themes[start..<min(start + columns, themes.count)]) { theme in
                        OnboardingThemeSwatch(
                            theme     : theme,
                            isSelected: viewModel.selectedTheme == theme
                        ) {
                            withAnimation(reducesMotion ? nil : .easeInOut(duration: 0.18)) {
                                viewModel.selectedTheme = theme
                            }
                        }
                    }
                }
            }
        }
    }

    private var editorSection: some View {
        OnboardingSection(title: "Editor") {
            settingRow("Font") {
                OnboardingFontMenu(
                    families : installedFonts,
                    selection: $viewModel.editorFontFamily
                )
            }

            Divider()

            settingRow("Size") {
                HStack(spacing: 6) {
                    TextField(
                        "Size",
                        text: $fontSizeDraft
                    )
                    .textFieldStyle(.roundedBorder)
                    .font(.callout.monospacedDigit())
                    .multilineTextAlignment(.trailing)
                    .frame(width: 48)
                    .focused($isFontSizeFocused)
                    .onChange(of: fontSizeDraft) { _, newValue in
                        if let parsed = Int(newValue.trimmingCharacters(in: .whitespaces)),
                           OnboardingViewModel.editorFontSizeRange.contains(parsed) {
                            viewModel.editorFontSize = parsed
                        }
                    }
                    .onSubmit(commitFontSizeDraft)
                    .onChange(of: isFontSizeFocused) { _, focused in
                        if !focused {
                            commitFontSizeDraft()
                        }
                    }
                    .accessibilityLabel("Editor font size")

                    Text("pt")
                        .font(.callout)
                        .foregroundStyle(.secondary)

                    Stepper(
                        "Editor font size",
                        value: $viewModel.editorFontSize,
                        in   : OnboardingViewModel.editorFontSizeRange
                    )
                    .labelsHidden()
                    .accessibilityValue("\(viewModel.editorFontSize) points")
                }
            }

            Divider()

            settingRow("Line spacing") {
                Picker("Line spacing", selection: $viewModel.editorLineSpacing) {
                    ForEach(OnboardingViewModel.LineSpacing.allCases) { spacing in
                        Text(spacing.title).tag(spacing)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .tint(.primary)
                .foregroundStyle(.primary)
                .fixedSize()
            }
        }
    }

    private func commitFontSizeDraft() {
        let range = OnboardingViewModel.editorFontSizeRange
        if let parsed = Int(fontSizeDraft.trimmingCharacters(in: .whitespaces)) {
            let clamped = min(max(parsed, range.lowerBound), range.upperBound)
            viewModel.editorFontSize = clamped
            fontSizeDraft = String(clamped)
        } else {
            fontSizeDraft = String(viewModel.editorFontSize)
        }
    }

    private func settingRow<Control: View>(
        _ title             : String,
        @ViewBuilder control: () -> Control
    ) -> some View {
        HStack(spacing: 12) {
            Text(title)
                .font(.callout.weight(.medium))
                .foregroundStyle(.primary)

            Spacer(minLength: 12)

            control()
        }
        .padding(.horizontal, OnboardingLayout.cardInset)
        .frame(height: 42)
    }
}
#endif
