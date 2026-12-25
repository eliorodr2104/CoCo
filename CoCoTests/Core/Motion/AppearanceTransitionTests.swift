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
            permissionPolicy : ProviderPermissionPolicy(storageURL: nil),
            mcpStore         : MCPServerStore(fileURL: nil),
            preferencesStore : PreferencesStore(fileURL: nil),
            shortcutStore    : ShortcutBindingsStore(fileURL: nil),
            conversationStore: DurableConversationStore(storageURL: nil),
            cliProxy         : CLIProxyStore(file: CLIProxyConfigurationFile(fileURL: nil))
        )

        // Every switch really changes the appearance, and each is timed five times. The best time is what the
        // switch costs: one alone also holds the first use of an appearance (2 to 6 ms) and any wait for a
        // core behind what runs beside this test, which took a 0.5 ms switch to 4 ms of wall time and is the
        // likely source of the 17 to 20 ms seen now and then. A switch that is slow or blocks by itself is
        // so every time.
        let clock = ContinuousClock()
        var lightMs  = Double.infinity
        var systemMs = Double.infinity
        var darkMs   = Double.infinity
        func apply() -> Double {
            let start = clock.now
            services.applyAppearance()
            return milliseconds(from: start, to: clock.now)
        }

        for _ in 0..<5 {
            services.appearanceChoice = .light
            lightMs = min(lightMs, apply())
            #expect(NSApplication.shared.appearance?.name == .aqua)

            // Simulate a stale per-window override left by SwiftUI `.preferredColorScheme`.
            probeWindow.appearance = NSAppearance(named: .aqua)

            services.appearanceChoice = .system
            systemMs = min(systemMs, apply())
            #expect(NSApplication.shared.appearance == nil)
            #expect(probeWindow.appearance == nil)

            services.appearanceChoice = .dark
            darkMs = min(darkMs, apply())
            #expect(NSApplication.shared.appearance?.name == .darkAqua)
        }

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
