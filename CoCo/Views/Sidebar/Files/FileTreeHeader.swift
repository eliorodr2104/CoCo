#if os(macOS)
import SwiftUI

/// Whose files are under it, and on which branch they are.
struct FileTreeHeader: View {

    let project: String
    /// Whose branch is read here and not in the tree, which would be drawn again with it.
    let toolbar: ChatToolbarModel

    var body: some View {
        HStack(spacing: SidebarMetrics.railGap) {
            Image(systemName: "folder")
                .font(.system(size: 11.5, weight: .medium))
                .frame(width: SidebarMetrics.rail)
                .accessibilityHidden(true)
            Text(project)
                .font(.system(size: 12, weight: .semibold))
                .truncationMode(.middle)
                .layoutPriority(1)
            Spacer(minLength: 0)
            if let branch = toolbar.git?.branch {
                HStack(spacing: 4) {
                    Image(systemName: "arrow.triangle.branch")
                        .font(.system(size: 9.5, weight: .medium))
                        .accessibilityHidden(true)
                    Text(branch)
                        .font(.system(size: 11))
                        .truncationMode(.middle)
                }
                .help("On the branch \(branch)")
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("On the branch \(branch)")
            }
        }
        .foregroundStyle(SidebarInk.quiet)
        .lineLimit(1)
        .padding(.horizontal, SidebarMetrics.rowPadding)
        .frame(height: SidebarRow.headerHeight)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}
#endif
