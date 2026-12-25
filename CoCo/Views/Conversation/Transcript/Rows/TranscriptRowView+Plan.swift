#if os(macOS)
import AppKit

extension TranscriptRowView {

    // MARK: Rail

    /// The nodes of a plan's steps and the line through them, each at the height of its step's first line.
    func showPlanRail(_ row: PreparedRow, isSame: Bool) {
        guard case .plan(let steps, _, let isLive) = row.item.kind, let header = row.geometry.blocks.first else {
            planRail?.isHidden = true
            return
        }

        let view = planRail ?? PlanRailView()
        if planRail == nil {
            planRail = view
            addSubview(view)
        }
        // On whole pixels, as a line is one and a half points wide.
        view.frame    = CGRect(x: header.minX + ToolLineMetrics.icon / 2 + 0.25 - PlanRailView.width / 2, y: 0, width: PlanRailView.width, height: row.geometry.height)
        view.isHidden = false
        view.show(
            PlanRailView.Rail(
                states: steps.map(\.state),
                top   : ToolLineMetrics.icon(in: header).maxY,
                nodes : steps.indices.compactMap { planTitle($0, of: row).map { stepLine(in: $0).midY } },
                isLive: isLive,
                theme : style.theme
            ),
            isSame: isSame
        )
    }

    // MARK: Steps

    /// The title of the step at `index`, as wide as the column: where it opens and closes, and what the hover lights.
    func planTitle(_ index: Int, of row: PreparedRow) -> CGRect? {
        planBlock(index, of: row).map { row.geometry.blocks[$0] }
    }

    private func planBlock(_ index: Int, of row: PreparedRow) -> Int? {
        row.text.blocks.firstIndex { if case .planStep(index, _) = $0.kind { true } else { false } }
    }

    func planStep(at point: CGPoint) -> Int? {
        guard let row, case .plan(let steps, _, _) = row.item.kind else { return nil }

        return steps.indices.first { planTitle($0, of: row)?.contains(point) == true }
    }

    /// The ground of the step under the pointer or the keyboard, and its chevron, which stays while it is open.
    func drawPlanStep(_ index: Int, isOpen: Bool, block: Int, in frame: CGRect) {
        let isFocused = focusedAction == .togglePlanStep(index: index)
        let around    = NSBezierPath(cgPath: CoCoRadii.path(
            CGRect(x: frame.minX + ToolLineMetrics.textInset - ToolLineMetrics.outset, y: frame.minY + 1, width: frame.width - ToolLineMetrics.textInset + ToolLineMetrics.outset, height: frame.height - 2),
            radius: CoCoRadii.control
        ))
        if hoveredPlanStep == index {
            NSColor.labelColor.withAlphaComponent(0.06).setFill()
            around.fill()
        }
        if isFocused { strokeFocus(around) }
        guard isOpen || isFocused || hoveredPlanStep == index, let (_, manager, container) = stacks[block] else { return }

        let line = stepLine(in: frame)
        let end  = textFrame(of: block).minX + manager.usedRect(for: container).maxX
        draw(
            symbol: isOpen ? "chevron.down" : "chevron.right",
            size  : 8.5,
            weight: .semibold,
            color : Self.iconColor,
            in    : CGRect(x: end + ToolLineMetrics.columnGap, y: line.midY - ToolLineMetrics.mark / 2, width: ToolLineMetrics.mark, height: ToolLineMetrics.mark)
        )
    }

    func drawPlanIcon(in header: CGRect) {
        draw(symbol: "checklist", size: 12.5, weight: .medium, color: Self.iconColor, in: ToolLineMetrics.icon(in: header))
    }

    // MARK: Opening and closing

    /// What a step says under its first line, and where the next one starts.
    struct PlanFold {
        let step  : Int
        let top   : CGFloat
        let bottom: CGFloat
        /// The first block after it.
        let next  : Int
        var detail: NSImage?
    }

    private func planFold(_ step: Int, of row: PreparedRow) -> PlanFold? {
        guard let block = planBlock(step, of: row) else { return nil }

        let next = block + (row.text.blocks.indices.contains(block + 1) && row.text.blocks[block + 1].kind == .planDetail(index: step) ? 2 : 1)
        return PlanFold(
            step  : step,
            top   : stepLine(in: row.geometry.blocks[block]).maxY - ToolLineMetrics.stepVertical,
            bottom: row.geometry.blocks[next - 1].maxY,
            next  : next
        )
    }

    /// The step that `new` opens or closes and nothing else, if that can be seen: with a picture of what it said when
    /// it closes, so this comes before `new` is shown.
    func foldingPlan(to new: PreparedRow) -> PlanFold? {
        guard let old = row, old.item.id == new.item.id, old.geometry.rowWidth == new.geometry.rowWidth, window != nil,
              case .plan(let before, let wasOpen, _) = old.item.kind, case .plan(let after, let isOpen, _) = new.item.kind,
              before == after, !MotionPreferences.reducesMotion
        else { return nil }

        let toggled = wasOpen.symmetricDifference(isOpen)
        guard toggled.count == 1, let step = toggled.first, var fold = planFold(step, of: old) else { return nil }

        endPlanFold()
        if wasOpen.contains(step) { fold.detail = planPicture(of: fold, in: old) }
        return fold
    }

    private func planPicture(of fold: PlanFold, in row: PreparedRow) -> NSImage? {
        let area = CGRect(x: 0, y: fold.top, width: row.geometry.rowWidth, height: fold.bottom - fold.top)
        return picture(of: area) { (max(0, fold.next - 2) ..< fold.next).forEach { drawBlock(at: $0, of: row) } }
    }

    /// Plays the step from as it was in `before` to as the row shows it now.
    func playPlanFold(from before: PlanFold) {
        guard let row, let after = planFold(before.step, of: row) else { return }

        let isOpening = after.bottom > before.bottom
        guard let detail = isOpening ? planPicture(of: after, in: row) : before.detail else { return }

        let (opened, closed) = isOpening ? (after, before) : (before, after)
        // No more of the steps under it than can be seen meanwhile.
        let room  = (enclosingScrollView?.contentView.bounds.height ?? bounds.height) + opened.bottom - closed.bottom
        let below = CGRect(x: 0, y: after.bottom, width: row.geometry.rowWidth, height: min(room, row.geometry.surface.maxY - after.bottom))
        let steps = below.height < 1 ? nil : picture(of: below) {
            for index in row.text.blocks.indices.dropFirst(after.next) where row.geometry.blocks[index].intersects(below) {
                drawBlock(at: index, of: row)
            }
        }
        let view = PlanFoldView(frame: CGRect(x: 0, y: after.top, width: row.geometry.rowWidth, height: row.geometry.height - after.top))
        addSubview(view, positioned: .below, relativeTo: planRail)
        planFoldView = view
        needsDisplay = true
        view.play(
            detail   : detail,
            below    : steps,
            closed   : closed.bottom - closed.top,
            opened   : opened.bottom - opened.top,
            isOpening: isOpening
        ) { [weak self, weak view] in
            guard let self, let view, self.planFoldView === view else { return }

            self.endPlanFold()
        }
    }

    func endPlanFold() {
        guard let planFoldView else { return }

        planFoldView.removeFromSuperview()
        self.planFoldView = nil
        needsDisplay = true
    }

    private func picture(of area: CGRect, drawing body: () -> Void) -> NSImage? {
        image(of: area, drawing: body).map { NSImage(cgImage: $0, size: area.size) }
    }
}
#endif
