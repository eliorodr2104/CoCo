#if os(macOS)
import AppKit
import Observation
import SwiftUI

/// Empty views that lie behind the parts the way into the app starts from and leads to, and say where
/// they are when asked. Nothing is measured while nobody asks.
@MainActor
@Observable
final class OnboardingDepartureMarks {

    /// The parts the workspace is built in behind the picture, one after the other. The first has what the composer
    /// gets its place from: the drop hangs over it, and does not wait for the rest.
    enum Stage: Int {
        case composer, sidebar, home
    }

    /// The workspace is being built behind the picture that is about to turn into it, which it has to
    /// match from the start: nothing in it may come in with a movement of its own.
    var isCovering = false

    /// How far it is built. All of it, unless it takes the place of onboarding.
    var stage = Stage.home

    /// Behind everything, to know the window.
    @ObservationIgnored
    let window   = NSView()
    @ObservationIgnored
    let composer = NSView()
    @ObservationIgnored
    let welcome  = NSView()

    /// Where `mark` is in its window, from its top left corner; nil when it is not all in sight.
    static func frame(of mark: NSView) -> CGRect? {
        guard let window = mark.window, !mark.isHiddenOrHasHiddenAncestor else { return nil }
        let frame  = mark.convert(mark.bounds, to: nil)
        let bounds = CGRect(origin: .zero, size: window.frame.size)
        guard frame.width > 1, frame.height > 1, bounds.contains(frame) else { return nil }
        return CGRect(x: frame.minX, y: bounds.height - frame.maxY, width: frame.width, height: frame.height)
    }
}

extension EnvironmentValues {

    @Entry
    var departureMarks: OnboardingDepartureMarks?
}

extension View {

    /// Marks this view for the way into the app, when it is in a window that has one.
    func departureMark(_ mark: NSView?) -> some View {
        background {
            if let mark {
                WindowAnchor(view: mark)
            }
        }
    }
}
#endif
