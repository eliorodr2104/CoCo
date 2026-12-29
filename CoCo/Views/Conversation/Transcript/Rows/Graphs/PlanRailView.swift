#if os(macOS)
import AppKit
import QuartzCore
import SwiftUI

/// The line down a plan, from its icon through a node for each step, over the row that draws the words.
///
/// It is one stroked path with one gradient in it, so there is no joint to see: the light comes down it to the step
/// under way by moving the gradient's stops. The render server plays all of it, and nothing is drawn or laid out again
/// meanwhile.
final class PlanRailView: NSView {

    struct Rail: Equatable {
        let states: [PlanStep.State]
        /// Where the line starts, and the middle of each node.
        let top   : CGFloat
        let nodes : [CGFloat]
        /// The agent works by it now.
        let isLive: Bool
        let theme : CoCoTheme
    }

    static let width: CGFloat = 32
    /// How long a step takes to change, and the light to come to the next one.
    static let morph: CFTimeInterval = 0.45
    private static let lineWidth: CGFloat = 1.5
    /// Between two nodes the colours are mixed as the eye sees them, so that no step is grey.
    private static let blends = 4

    private let light = CAGradientLayer()
    private let line  = CAShapeLayer()
    private(set) var marks: [PlanNodeLayer] = []
    private(set) var rail : Rail?
    private var ink       : PlanInk?
    private var observers : [any NSObjectProtocol] = []

    /// Set by the tests.
    var reducesMotion: () -> Bool = { MotionPreferences.reducesMotion }
    var isInFront    : (NSWindow?) -> Bool = { $0?.isKeyWindow == true }

    override var isFlipped: Bool { true }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer         = true
        line.fillColor     = nil
        line.strokeColor   = .black
        line.lineWidth     = Self.lineWidth
        light.startPoint   = CGPoint(x: 0.5, y: 0)
        light.endPoint     = CGPoint(x: 0.5, y: 1)
        light.mask         = line
        layer?.addSublayer(light)
        // The row speaks for it.
        setAccessibilityElement(false)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        nil
    }

    isolated deinit {
        stopObserving()
    }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    // MARK: Showing

    /// `isSame` when it is the plan it showed before, which then turns into this one.
    func show(_ rail: Rail, isSame: Bool) {
        let before = isSame ? self.rail : nil
        guard before != rail || ink == nil else { return updateBreath() }

        let moves    = before?.nodes != rail.nodes || before?.top != rail.top
        let isDark   = effectiveAppearance.isDark
        let ink      = self.rail?.theme == rail.theme ? self.ink ?? PlanInk(theme: rail.theme, isDark: isDark) : PlanInk(theme: rail.theme, isDark: isDark)
        // More steps, or fewer, are another line.
        let isMorph  = before?.nodes.count == rail.nodes.count && window != nil && !reducesMotion()
        // In step with the rows under it (`TranscriptCell.slide`).
        let duration = isMorph ? before?.states == rail.states && moves ? TranscriptCell.motion : Self.morph : 0
        self.rail = rail
        self.ink  = ink
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        showLine(rail, after: isMorph ? before : nil, ink: ink, duration: duration)
        showMarks(rail, after: isMorph ? before : nil, ink: ink, duration: duration)
        CATransaction.commit()
        updateBreath()
    }

    private func showLine(_ rail: Rail, after before: Rail?, ink: PlanInk, duration: CFTimeInterval) {
        guard let last = rail.nodes.last else { return }

        let known = light.bounds.height
        light.frame = CGRect(x: 0, y: 0, width: Self.width, height: last)
        line.frame  = light.bounds
        line.morph("path", to: Self.path(of: rail), duration: duration)

        let colors = Self.colors(of: rail, ink: ink).map { ink.resolved($0) }
        let stops  = Self.stops(of: rail)
        guard duration > 0, let before, known > 0 else {
            ["colors", "locations"].forEach(light.removeAnimation)
            light.colors    = colors
            light.locations = stops as [NSNumber]
            return
        }
        // As they are now, on a line that may be longer by now. What is lit only now has its colours from the start.
        let shown = ((light.presentation() ?? light).locations ?? []).map { NSNumber(value: $0.doubleValue * known / last) }
        light.locations = shown
        let old = light.colors ?? []
        let perSegment = Self.blends + 3
        light.colors = old.count == colors.count ? colors.indices.map { index in
            Self.isLit(index / perSegment, in: before) ? old[index] : colors[index]
        } : colors
        light.removeAnimation(forKey: "locations")
        for (key, from, to) in [("locations", shown as [Any], stops as [Any]), ("colors", light.colors ?? [], colors)] {
            light.setValue(to, forKey: key)
            let move = CABasicAnimation(keyPath: key)
            move.fromValue      = from
            move.toValue        = to
            move.duration       = duration
            move.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            light.add(move, forKey: key)
        }
    }

    private func showMarks(_ rail: Rail, after before: Rail?, ink: PlanInk, duration: CFTimeInterval) {
        while marks.count > rail.nodes.count { marks.removeLast().removeFromSuperlayer() }
        while marks.count < rail.nodes.count {
            let mark = PlanNodeLayer()
            mark.contentsScale = scale
            layer?.addSublayer(mark)
            marks.append(mark)
        }
        for (index, mark) in marks.enumerated() {
            mark.morph("position", to: NSValue(point: CGPoint(x: Self.width / 2, y: rail.nodes[index])), duration: duration)
            // It lights up as the light gets there.
            let waits = before.map { $0.states[index] == .pending && !Self.isLit(index, in: $0) && Self.isLit(index, in: rail) } ?? false
            mark.show(rail.states[index], ink: ink, isLive: rail.isLive, duration: duration, delay: waits ? duration * 0.6 : 0)
        }
    }

    // MARK: The line

    /// Its parts end on the nodes' own lines, which cover the ends.
    static func path(of rail: Rail) -> CGPath {
        let path = CGMutablePath()
        var top  = rail.top
        for node in rail.nodes {
            path.move(to: CGPoint(x: width / 2, y: top))
            path.addLine(to: CGPoint(x: width / 2, y: node - PlanNodeLayer.radius))
            top = node + PlanNodeLayer.radius
        }
        return path
    }

    /// Whether the light is through the part of the line that comes down to the node at `index`.
    static func isLit(_ index: Int, in rail: Rail) -> Bool {
        rail.states[index] != .pending || index > 0 && rail.states[index - 1] == .completed
    }

    /// For each part of the line its colours from the one node's to the other's, then those of what is not lit.
    private static func colors(of rail: Rail, ink: PlanInk) -> [Color] {
        func color(_ index: Int) -> Color {
            rail.states.indices.contains(index) && rail.states[index] != .pending ? ink.color(of: rail.states[index]) : ink.rest
        }
        return rail.nodes.indices.flatMap { index in
            TranscriptColors.blend(color(index - 1), color(index), steps: blends) + [ink.rest, ink.rest]
        }
    }

    /// Where each of the colours is, from 0 to 1 down the line. What is not lit has no length, and starts under the node.
    static func stops(of rail: Rail) -> [Double] {
        guard let last = rail.nodes.last, last > 0 else { return [] }

        var top = rail.top
        return rail.nodes.indices.flatMap { index in
            let node = rail.nodes[index]
            let end  = isLit(index, in: rail) ? node : top
            defer { top = node }
            return ((0 ... blends).map { top + (end - top) * CGFloat($0) / CGFloat(blends) } + [end, node]).map { Double($0 / last) }
        }
    }

    // MARK: Breath

    private func updateBreath() {
        let isAlive = rail?.isLive == true && !isHiddenOrHasHiddenAncestor && isInFront(window) && !reducesMotion()
        marks.forEach { $0.breathe(isAlive) }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        stopObserving()
        if let window {
            for name in [NSWindow.didBecomeKeyNotification, NSWindow.didResignKeyNotification] {
                observers.append(NotificationCenter.default.addObserver(forName: name, object: window, queue: .main) { [weak self] _ in
                    MainActor.assumeIsolated { self?.updateBreath() }
                })
            }
        }
        updateBreath()
    }

    private func stopObserving() {
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
    }

    override func viewDidHide() {
        super.viewDidHide()
        updateBreath()
    }

    override func viewDidUnhide() {
        super.viewDidUnhide()
        updateBreath()
    }

    // MARK: Looks

    private var scale: CGFloat { window?.backingScaleFactor ?? 2 }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        line.contentsScale = scale
        marks.forEach { $0.contentsScale = scale }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        ink = nil
        if let rail { show(rail, isSame: false) }
    }
}
#endif
