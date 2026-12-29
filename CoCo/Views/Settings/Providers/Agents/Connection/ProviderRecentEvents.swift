#if os(macOS)
import SwiftUI

/// The last things the connection of an agent did, newest first, without anything that was said in it.
struct ProviderRecentEvents: View {

    let events: [ProviderDiagnosticEvent]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Recently")
                .font(.system(size: 13, weight: .medium))
                .accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: 8) {
                ForEach(ProviderRecentEvent.list(of: events)) { ProviderRecentEventRow(event: $0) }
            }
        }
    }
}
#endif
