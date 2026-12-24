#if DEBUG && os(macOS)
import SwiftUI

/// Everything in the tree that moves, in one layer over the lines: the breath of chats at work, and the light that
/// goes along a root when something happens. With nothing going on it holds no layer at all.
struct PrototypeSapView: NSViewRepresentable {

    let rows     : [PrototypeRow]
    let lights   : [PrototypeLight]
    /// The window is in front, and the person lets things move.
    let isAlive  : Bool
    let isDimmed : (PrototypeChat) -> Bool
    let onArrival: (UUID) -> Void

    @Environment(\.cocoTheme)
    private var theme

    func makeNSView(context: Context) -> PrototypeSapLayerView {
        PrototypeSapLayerView()
    }

    func updateNSView(_ view: PrototypeSapLayerView, context: Context) {
        view.accent    = NSColor(Color(theme.accentColorName))
        view.onArrival = onArrival
        view.show(breaths: breaths, isAlive: isAlive)
        view.show(lights: lights.compactMap(path))
    }

    private var breaths: [PrototypeSapLayerView.Breath] {
        rows.compactMap { row in
            guard case .chat(let chat, _) = row.content, chat.thread.status == .working else { return nil }

            return PrototypeSapLayerView.Breath(
                id     : row.id,
                center : CGPoint(x: Self.left + PrototypeBranch.nodeX, y: row.anchorY),
                isFaint: isDimmed(chat)
            )
        }
    }

    /// Where the rail is in a row.
    private static let left = SidebarMetrics.rowPadding

    private func path(of light: PrototypeLight) -> PrototypeSapLayerView.Ray? {
        guard let header = rows.first(where: { $0.id == light.projectID }) else { return nil }

        let trunk = Self.left + PrototypeBranch.trunkX
        var points: PrototypeSapLayerView.Track?
        if let chat = light.chatID.flatMap({ id in rows.first { $0.id == id } }) {
            func place(_ point: CGPoint) -> CGPoint { CGPoint(x: Self.left + point.x, y: point.y) }
            let bend = PrototypeBranch.Bend(y: chat.anchorY, endX: PrototypeBranch.nodeX - PrototypeNode.radius)
            points = PrototypeSapLayerView.Track(
                from  : CGPoint(x: trunk, y: header.trunkTop),
                turn  : place(bend.fork),
                bend1 : place(bend.control1),
                bend2 : place(bend.control2),
                to    : place(bend.end)
            )
        }
        return PrototypeSapLayerView.Ray(
            id    : light.id,
            folder: CGPoint(x: trunk, y: header.anchorY),
            track : points,
            way   : light.way,
            isWarm: light.isWarm
        )
    }
}
#endif
