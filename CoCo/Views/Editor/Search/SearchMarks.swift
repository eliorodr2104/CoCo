#if os(macOS)
import AppKit
import CodeEditTextView

/// Marks the places the search found: under the text, and only those in sight, however many there are.
///
/// What the text view draws itself, the selection among it, is in a layer of its own under the first one that was added.
/// The rows of the text are over them all. So the boxes are added before anything else is, and at the depth of both: any
/// deeper, and the selection would cover the inner half of the line around the one the person is at.
@MainActor
final class SearchMarks {

    /// Of a box, before the first character and after the last, to keep the line around it clear of them.
    private static let margin: CGFloat = 2

    private let others = CAShapeLayer()
    private let one    = CAShapeLayer()

    private weak var textView: TextView?
    private var places   : [NSRange] = []
    private var current  : NSRange?
    private var observers: [any NSObjectProtocol] = []

    init(_ textView: TextView) {
        self.textView = textView
        for layer in [others, one] {
            // Where they are is where the text is, at once.
            layer.actions = ["path": NSNull(), "fillColor": NSNull(), "strokeColor": NSNull(), "shadowColor": NSNull()]
            layer.shadowOffset = .zero
            layer.shadowRadius = 5
        }
        others.lineWidth = 1
        one.lineWidth    = 1.5
        textView.layer?.insertSublayer(one, at: 0)
        textView.layer?.insertSublayer(others, at: 0)
        observers = [
            (NSView.boundsDidChangeNotification, textView.enclosingScrollView?.contentView),
            (NSView.frameDidChangeNotification, textView),
        ].map { name, view in
            NotificationCenter.default.addObserver(forName: name, object: view, queue: nil) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self, !self.places.isEmpty else { return }

                    self.draw()
                }
            }
        }
    }

    isolated deinit { observers.forEach(NotificationCenter.default.removeObserver) }

    func show(_ places: [NSRange], current: NSRange?) {
        let isFirst  = self.places.isEmpty && !places.isEmpty
        self.places  = places
        self.current = current
        draw()
        if isFirst, !MotionPreferences.reducesMotion { glow() }
    }

    func paint(_ palette: EditorPalette) {
        others.fillColor = NSColor(palette.selection).cgColor
        one.fillColor    = others.fillColor
        let accent = NSColor(palette.caret)
        one.strokeColor    = accent.cgColor
        others.strokeColor = accent.withAlphaComponent(0.45).cgColor
        for layer in [others, one] { layer.shadowColor = accent.cgColor }
    }

    /// Once, as they come. Nothing is left of it after that.
    private func glow() {
        let pulse = CAKeyframeAnimation(keyPath: "shadowOpacity")
        pulse.values   = [0, 0.9, 0]
        pulse.keyTimes = [0, 0.3, 1]
        pulse.duration = 0.7
        pulse.timingFunctions = [CAMediaTimingFunction(name: .easeOut), CAMediaTimingFunction(name: .easeInEaseOut)]
        for layer in [others, one] { layer.add(pulse, forKey: "glow") }
    }

    private func draw() {
        guard let textView else { return }

        let found = CGMutablePath()
        let at    = CGMutablePath()
        if !places.isEmpty {
            // Only a line that is laid out knows where its words are.
            textView.layoutManager.layoutLines()
        }
        if let sight = textView.visibleTextRange, let first = places.firstIndex(where: { $0.upperBound > sight.location }) {
            for place in places[first...].prefix(while: { $0.location < sight.upperBound }) where place.length > 0 {
                let isOne = place == current
                // All of the line is in the row, whatever is marked in the next one.
                let edge  = (isOne ? one : others).lineWidth / 2
                for rect in textView.layoutManager.rectsFor(range: place) {
                    (isOne ? at : found).addRoundedRect(in: rect.insetBy(dx: -Self.margin, dy: edge), cornerWidth: 3, cornerHeight: 3)
                }
            }
        }
        others.path = found
        one.path    = at
    }
}
#endif
