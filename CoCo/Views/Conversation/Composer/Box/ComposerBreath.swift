#if os(macOS)
import AppKit
import SwiftUI

/// Lets `light` fade down and up slowly for as long as it is `isActive`.
///
/// The endless part belongs to Core Animation. A repeating SwiftUI animation draws the whole composer again
/// on each frame, for minutes on end; this one costs the app nothing once it has begun.
struct ComposerBreath<Light: View>: NSViewRepresentable {

    let isActive: Bool
    let light   : Light

    func makeNSView(context: Context) -> Host {
        let host = Host(rootView: light)
        host.sizingOptions = []
        host.wantsLayer    = true
        return host
    }

    func updateNSView(
        _ host : Host,
        context: Context
    ) {
        host.rootView = light
        host.breathes = isActive
    }

    final class Host: NSHostingView<Light> {

        private static var key: String { "breath" }

        var breathes = false {
            didSet {
                if breathes != oldValue {
                    breathe()
                }
            }
        }

        override func hitTest(_ point: NSPoint) -> NSView? {
            nil
        }

        /// A layer drops its animations when it leaves the window.
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            breathe()
        }

        private func breathe() {
            guard let layer, window != nil else { return }

            let animation = CABasicAnimation(keyPath: "opacity")
            if breathes {
                animation.fromValue                 = 1
                animation.toValue                   = 0.4
                animation.duration                  = 1.9
                animation.autoreverses              = true
                animation.repeatCount               = .infinity
                animation.timingFunction            = CAMediaTimingFunction(name: .easeInEaseOut)
                // Too slow a change for more frames to show.
                animation.preferredFrameRateRange   = CAFrameRateRange(minimum: 15, maximum: 30, preferred: 30)
            } else {
                guard layer.animation(forKey: Self.key) != nil else { return }

                animation.fromValue = layer.presentation()?.opacity ?? 1
                animation.toValue   = 1
                animation.duration  = 0.3
            }
            layer.add(animation, forKey: Self.key)
        }
    }
}
#endif
