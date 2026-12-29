#if os(macOS)
import Foundation

extension AppServices {

    /// Makes code a step larger or smaller, as far as Settings goes, or gives it the size it started with.
    func zoomEditorFont(by step: Int?) {
        let range = OnboardingViewModel.editorFontSizeRange
        let size  = step.map { min(max(activeEditorFontSize + $0, range.lowerBound), range.upperBound) }
            ?? EditorTypography.default.size
        guard size != activeEditorFontSize else { return }

        activeEditorFontSize = size
        persistDeviceAppearanceAndEditor()
    }
}
#endif
