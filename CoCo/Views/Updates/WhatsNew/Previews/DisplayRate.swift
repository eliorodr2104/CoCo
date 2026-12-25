#if os(macOS)
import AppKit

/// How fast the display a window is on can go, and which of the two kinds Apple makes that is.
nonisolated struct DisplayRate: Equatable, Sendable {

    enum Tier: Int, CaseIterable {
        case retina    = 60
        case proMotion = 120

        /// In Apple's words.
        var title: String {
            switch self {
            case .retina:    "Retina 60 Hz"
            case .proMotion: "ProMotion 120 Hz"
            }
        }
    }

    let rate   : Int
    let isApple: Bool

    /// The nearer one, as other makers have rates of their own.
    var tier: Tier { rate < 90 ? .retina : .proMotion }

    /// Another maker's display has neither of Apple's names.
    var title: String { "Your display · \(isApple ? tier.title : "\(rate) Hz")" }
}

extension DisplayRate {

    private static let appleVendor: UInt32 = 0x610

    @MainActor
    init?(_ screen: NSScreen?) {
        guard let screen, let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID else { return nil }

        self.init(rate: screen.maximumFramesPerSecond, isApple: CGDisplayVendorNumber(id) == Self.appleVendor)
    }
}
#endif
