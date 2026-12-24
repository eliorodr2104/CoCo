#if os(macOS)
import SwiftUI

/// Lines added and taken away, as `+4 −2`. A side with none is left out.
struct LineCounts: View {

    let additions: Int
    let deletions: Int

    @Environment(\.cocoTheme)
    private var theme

    @Environment(\.colorScheme)
    private var colorScheme

    var body: some View {
        HStack(spacing: 4) {
            if additions > 0 {
                Text("+\(additions)")
                    .foregroundStyle(Color.green.legible(in: colorScheme, on: theme))
            }
            if deletions > 0 {
                Text("−\(deletions)")
                    .foregroundStyle(Color.red.legible(in: colorScheme, on: theme))
            }
        }
        .monospacedDigit()
        .lineLimit(1)
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(additions) lines added, \(deletions) removed")
    }
}
#endif
