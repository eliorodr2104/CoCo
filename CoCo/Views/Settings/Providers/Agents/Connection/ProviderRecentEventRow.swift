#if os(macOS)
import SwiftUI

/// One line of `ProviderRecentEvents`: what it was, how it went, how long it took and when.
struct ProviderRecentEventRow: View {

    private static let side: CGFloat = 22
    private static let tint = 0.14

    let event: ProviderRecentEvent

    @Environment(\.cocoTheme)
    private var theme

    @Environment(\.colorScheme)
    private var colorScheme

    private var color: Color? {
        switch event.tone {
        case .success:   .green
        case .plain:     nil
        case .attention: .orange
        case .failure:   .red
        }
    }

    var body: some View {
        let ink = color.map { SettingsInk.word($0, in: colorScheme, on: theme) }

        HStack(spacing: 10) {
            Image(systemName: event.symbol)
                .font(.system(size: 9.5, weight: .bold))
                .foregroundStyle(ink ?? SettingsInk.quiet)
                .frame(width: Self.side, height: Self.side)
                .background((color ?? .primary).opacity(color == nil ? SettingsInk.track : Self.tint), in: Circle())
                .accessibilityHidden(true)
            Text(event.words)
                .font(.system(size: 12.5))
                // What went well is told by its symbol. Only what asks for a look has words in a colour.
                .foregroundStyle(event.tone == .failure ? ink ?? .primary : .primary)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let duration = event.duration {
                Text(duration)
                    .foregroundStyle(SettingsInk.quiet)
            }
            Text(event.time())
                .foregroundStyle(SettingsInk.quiet)
                .frame(minWidth: 56, alignment: .trailing)
                .help(event.timestamp.formatted(date: .abbreviated, time: .standard))
        }
        .font(.system(size: 11.5).monospacedDigit())
        .accessibilityElement(children: .combine)
    }
}
#endif
