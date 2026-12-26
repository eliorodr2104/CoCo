#if os(macOS)
import SwiftUI

/// The last things the connection of an agent did, without anything that was said in it.
struct ProviderRecentEvents: View {

    let events: [ProviderDiagnosticEvent]

    var body: some View {
        ProviderDetailRow(title: "Recently") {
            VStack(alignment: .leading, spacing: 5) {
                ForEach(events) { event in
                    HStack(spacing: 8) {
                        Text(event.title)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Text(event.outcomeTitle)
                        if event.durationMs != nil {
                            Text(event.durationTitle)
                        }
                        Text(event.timestamp, format: .dateTime.hour().minute())
                            .foregroundStyle(SettingsInk.quiet)
                    }
                    .font(.system(size: 12).monospacedDigit())
                    .lineLimit(1)
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }
}
#endif
