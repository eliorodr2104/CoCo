import SwiftUI

/// The measures the cards of Settings share, so that what is in one lines up with what is in another.
nonisolated enum SettingsRowMetrics {

    static let inset    : CGFloat = 14
    static let vertical : CGFloat = 10
    static let minHeight: CGFloat = 44

    /// Between one card and the name of the next.
    static let sectionGap: CGFloat = 26

    /// Of what is in the window's toolbar: as tall as the glass the system puts there.
    static let toolbarHeight: CGFloat = 36

    /// Of a pane's column. Wider, the ends of a row are too far apart to be read as one.
    static let paneWidth : CGFloat = 640
    static let paneMargin: CGFloat = 28
}

extension View {

    /// Takes the whole width of a card, for what is not a title with a control.
    func settingsBlock() -> some View {
        padding(.horizontal, SettingsRowMetrics.inset)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}
