#if os(macOS)
import SwiftUI

/// Where a piece flies from the chat to the composer. It lies over both and takes no clicks.
struct PieceFlightView: View {

    let flight: PieceFlight

    @Environment(\.cocoTheme)
    private var theme

    var body: some View {
        // A view of AppKit's hides the pointers of all that is behind it, clicks or no clicks: over the window it would
        // take the one that resizes the columns. So it has room only while a piece is on its way.
        let isFlying = flight.load != nil

        Layer(flight: flight, light: NSColor(named: theme.accentColorName) ?? .controlAccentColor, load: flight.load?.id)
            .frame(width: isFlying ? nil : 0, height: isFlying ? nil : 0)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .task {
                // The first piece does not wait for the shader.
                await Task.detached(priority: .utility) { _ = PieceRenderer.shared }.value
            }
    }

    private struct Layer: NSViewRepresentable {

        let flight: PieceFlight
        let light : NSColor
        /// Only to be told of a new one.
        let load  : PieceFlight.Load.ID?

        func makeNSView(context: Context) -> PieceFlightLayerView {
            PieceFlightLayerView(flight: flight)
        }

        func updateNSView(_ view: PieceFlightLayerView, context: Context) {
            view.light = light
            view.follow()
        }
    }
}
#endif
