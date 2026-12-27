#if os(macOS)
import AppKit
import CodeEditTextView

/// Marks the places the search found: under the text, and only those in sight, however many there are.
@MainActor
final class SearchMarks {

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
            layer.actions   = ["path": NSNull(), "fillColor": NSNull(), "strokeColor": NSNull()]
            layer.zPosition = -1
            textView.layer?.addSublayer(layer)
        }
        one.lineWidth = 1.5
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
        self.places  = places
        self.current = current
        draw()
    }

    func paint(_ palette: EditorPalette) {
        others.fillColor = NSColor(palette.selection).cgColor
        one.fillColor    = others.fillColor
        one.strokeColor  = NSColor(palette.caret).cgColor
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
                for rect in textView.layoutManager.rectsFor(range: place) {
                    (place == current ? at : found).addRoundedRect(in: rect.insetBy(dx: -1, dy: 0), cornerWidth: 3, cornerHeight: 3)
                }
            }
        }
        others.path = found
        one.path    = at
    }
}
#endif
