import CoreGraphics

/// The way the filters open, turned by a quarter from the composer's: the button comes out of the search pill and
/// swells, a drop leaves it and crosses the edge of the sidebar, and there it opens into the panel.
nonisolated struct SidebarFilterMorph: Equatable, Sendable {

    struct Pose: Equatable, Sendable {

        var newChat: CGRect
        /// How far inside the new chat's button its glass is: all of it once the pill has its place.
        var drowned: CGFloat
        /// The search, from the new chat's button to the edge, or to the filters' button once that is out.
        var pill   : CGRect
        /// The filters' button, swollen or not.
        var filter : CGRect
        /// How far inside the button its glass is. Two glasses with one edge between them swell where they meet, so in
        /// the pill there is none of it.
        var sunk   : CGFloat
        /// The drop, and then the panel it turns into.
        var glass  : CGRect
        var radius : CGFloat
        /// How much of what is in the panel can be seen.
        var content: CGFloat
    }

    static let dropSide: CGFloat = 30

    /// The room the sidebar keeps for the toolbar.
    let slot       : CGRect
    let filterWidth: CGFloat
    let panel      : CGRect

    /// `progress` is 0 with everything in the button and 1 with the panel open. It may go a little past. `files` is 0 over
    /// the chats and 1 over the project's files, where nothing is begun: the pill takes the new chat's button in.
    func pose(at progress: CGFloat, files: CGFloat = 0) -> Pose {
        let button = CGRect(x: slot.maxX - filterWidth, y: slot.minY, width: filterWidth, height: slot.height)
        let start  = slot.minX + (slot.height + SidebarToolbar.gap) * (1 - min(max(files, 0), 1))
        // The button's glass is up at the edge before the pill leaves it there.
        let rise   = Self.ramp(progress, 0, 0.08)
        let apart  = Self.ramp(progress, 0.06, 0.36) * (filterWidth + SidebarToolbar.gap)
        let swell  = Self.ramp(progress, 0.10, 0.28) - Self.ramp(progress, 0.42, 0.72)
        let travel = Self.ramp(progress, 0.10, 0.56)
        let open   = progress > 1 ? 1 + (progress - 1) * 0.5 : Self.ramp(progress, 0.46, 1)

        // Longer and thinner while it runs, as a drop is that is pulled.
        let pull   = sin(.pi * travel)
        let size   = CGSize(
            width : Self.dropSide * (0.7 + 0.3 * travel) * (1 + 0.55 * pull),
            height: Self.dropSide * (0.7 + 0.3 * travel) * (1 - 0.22 * pull)
        )
        let center = CGPoint(
            x: button.midX + (panel.minX + Self.dropSide / 2 - button.midX) * travel,
            y: button.midY
        )
        let drop   = CGRect(
            x     : center.x - size.width / 2,
            y     : center.y - size.height / 2,
            width : size.width,
            height: size.height
        )
        let glass  = CGRect(
            x     : drop.minX + (panel.minX - drop.minX) * open,
            y     : drop.minY + (panel.minY - drop.minY) * open,
            width : drop.width + (panel.width - drop.width) * open,
            height: drop.height + (panel.height - drop.height) * open
        )
        let round  = min(size.width, size.height) / 2
        return Pose(
            newChat: CGRect(x: slot.minX, y: slot.minY, width: slot.height, height: slot.height),
            drowned: slot.height / 2 * Self.ramp(files, 0.4, 0.95),
            pill   : CGRect(x: start, y: slot.minY, width: max(slot.maxX - start - apart, 0), height: slot.height),
            filter : button.insetBy(dx: -3 * swell, dy: -2 * swell).offsetBy(dx: 2 * swell, dy: 0),
            sunk   : slot.height / 2 * (1 - rise),
            glass  : glass,
            radius : round + (CoCoRadii.sheet - round) * min(open, 1),
            content: Self.ramp(progress, 0.68, 0.96)
        )
    }

    /// 0 up to `from`, 1 from `to` on, and smooth between them.
    private static func ramp(_ value: CGFloat, _ from: CGFloat, _ to: CGFloat) -> CGFloat {
        let share = min(max((value - from) / (to - from), 0), 1)
        return share * share * (3 - 2 * share)
    }
}
