#if os(macOS)
import AppKit
import CoreGraphics
import Testing
@testable import CoCo

struct AppearanceTransitionTests {

    @Test("The circle reaches the farthest corner of every window, from inside or outside them")
    func radiusCoversEveryWindow() {
        let window = CGRect(x: 0, y: 0, width: 300, height: 400)
        #expect(AppearanceTransition.radius(from: .zero, covering: [window]) == 500)
        #expect(AppearanceTransition.radius(from: CGPoint(x: 150, y: 200), covering: [window]) == 250)

        let other = CGRect(x: 600, y: 0, width: 200, height: 600)
        #expect(AppearanceTransition.radius(from: .zero, covering: [window, other]) == 1000)
        #expect(AppearanceTransition.radius(from: .zero, covering: []) == 0)
    }

    @MainActor
    @Test("Returning from Light to System clears both app and per-window appearance overrides without hanging")
    func systemAppearanceClearsOverridesAndStaysFast() {
        let saved = NSApplication.shared.appearance
        let probeWindow = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 320, height: 240),
            styleMask  : [.titled],
            backing    : .buffered,
            defer      : false
        )
        // Closing would release it a second time, and crash the test run.
        probeWindow.isReleasedWhenClosed = false
        defer {
            probeWindow.close()
            NSApplication.shared.appearance = saved
        }

        let services = AppServices(
            permissionPolicy : ACPPermissionPolicy(storageURL: nil),
            mcpStore         : MCPServerStore(fileURL: nil),
            preferencesStore : PreferencesStore(fileURL: nil),
            shortcutStore    : ShortcutBindingsStore(fileURL: nil),
            conversationStore: DurableConversationStore(storageURL: nil)
        )

        let clock = ContinuousClock()
        services.appearanceChoice = .light
        let t0 = clock.now
        services.applyAppearance()
        let lightMs = milliseconds(from: t0, to: clock.now)
        #expect(NSApplication.shared.appearance?.name == .aqua)

        // Simulate a stale per-window override left by SwiftUI `.preferredColorScheme`.
        probeWindow.appearance = NSAppearance(named: .aqua)

        services.appearanceChoice = .system
        let t1 = clock.now
        services.applyAppearance()
        let systemMs = milliseconds(from: t1, to: clock.now)
        #expect(NSApplication.shared.appearance == nil)
        #expect(probeWindow.appearance == nil)

        services.appearanceChoice = .dark
        let t2 = clock.now
        services.applyAppearance()
        let darkMs = milliseconds(from: t2, to: clock.now)
        #expect(NSApplication.shared.appearance?.name == .darkAqua)

        // Main-thread apply cost must stay well below a single 60 Hz frame budget (16.7 ms).
        #expect(lightMs < 16.7)
        #expect(systemMs < 16.7)
        #expect(darkMs < 16.7)
    }

    private func milliseconds(
        from start: ContinuousClock.Instant,
        to end    : ContinuousClock.Instant
    ) -> Double {
        let components = (end - start).components
        return Double(components.seconds) * 1_000 + Double(components.attoseconds) / 1_000_000_000_000_000
    }
}
#endif
