import CoreGraphics

/// Columns shared by the sidebar's search field, project headers and thread rows: everything starts
/// and ends on the same edges, and the words of a header and of its rows line up.
nonisolated enum SidebarMetrics {

    /// Around the column's content, the same on both sides.
    static let margin       : CGFloat = 10
    /// Inside a header or a row, before the rail and after the last control.
    static let rowPadding   : CGFloat = 8
    /// The slot of a project's folder and, under it, of its threads' states.
    static let rail         : CGFloat = 16
    static let railGap      : CGFloat = 8
    static let controlHeight: CGFloat = 32
    static let sectionGap   : CGFloat = 16
}
