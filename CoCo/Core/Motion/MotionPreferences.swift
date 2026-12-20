#if os(macOS)
import AppKit

/// Reads system accessibility motion settings.
enum MotionPreferences {
    static var reducesMotion: Bool {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }

    static var reducesTransparency: Bool {
        NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
    }
}
#endif
