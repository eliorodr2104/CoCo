#if os(macOS)
import SwiftUI

/// The columns the names of the diagnostics share with what is under them.
struct DiagnosticColumns: View {

    static let agentWidth: CGFloat = 100

    let agent   : String
    let event   : String
    let result  : String
    let duration: String
    /// Nil over the columns, where nothing opens.
    var isOpen  : Bool?

    var body: some View {
        HStack(spacing: 10) {
            Text(agent).frame(width: Self.agentWidth, alignment: .leading)
            Text(event).frame(maxWidth: .infinity, alignment: .leading)
            Text(result).frame(width: 112, alignment: .leading)
            Text(duration).frame(width: 60, alignment: .trailing)
            SettingsChevron(isOpen: isOpen ?? false)
                .opacity(isOpen == nil ? 0 : 1)
        }
        .lineLimit(1)
        .padding(.horizontal, SettingsRowMetrics.inset)
    }
}
#endif
