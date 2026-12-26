#if os(macOS)
import AppKit
import SwiftUI
import Testing
@testable import CoCo

/// The Settings window over services that keep nothing, on no screen.
@MainActor
@Suite("Settings toolbar", .serialized, .timeLimit(.minutes(1)))
struct SettingsToolbarTests {

    private final class Bench {

        let navigation = SettingsNavigation()
        let window     = NSWindow(
            contentRect: CGRect(x: -6000, y: -6000, width: 940, height: 700),
            styleMask  : [.titled, .closable, .resizable, .fullSizeContentView],
            backing    : .buffered,
            defer      : false
        )

        init() {
            window.isReleasedWhenClosed  = false
            window.contentViewController = NSHostingController(
                rootView: CoCoSettingsView(services: .makePreviewServices(), navigation: navigation)
            )
            window.setFrame(CGRect(x: -6000, y: -6000, width: 940, height: 700), display: true)
        }

        /// The app's own items, by where they are in the window.
        var items: [CGRect] {
            (window.toolbar?.visibleItems ?? []).compactMap(\.view).map { $0.convert($0.bounds, to: nil) }
        }

        /// Where the last thing drawn in the item ends. The item itself keeps its frame while SwiftUI moves what is in it.
        var drawnEdge: CGFloat {
            func edges(of layer: CALayer, in root: CALayer) -> [CGFloat] {
                let own = layer.bounds.isEmpty || layer === root ? [] : [layer.convert(layer.bounds, to: root).maxX]
                return own + (layer.sublayers ?? []).flatMap { edges(of: $0, in: root) }
            }
            let layers = (window.toolbar?.visibleItems ?? []).compactMap(\.view?.layer)
            return layers.flatMap { edges(of: $0, in: $0) }.max() ?? 0
        }

        func rest() async throws {
            let end = ContinuousClock.now + .milliseconds(500)
            try await TerminalBench.wait {
                window.contentView?.layoutSubtreeIfNeeded()
                return ContinuousClock.now > end
            }
        }
    }

    @Test("No pane adds an item or moves the one there is, on the way to it either")
    func steady() async throws {
        let bench = Bench()
        bench.window.orderFrontRegardless()
        try await bench.rest()
        let items = bench.items
        let edge  = bench.drawnEdge
        #expect(items.count == 1)
        #expect(edge > 100)
        for tab in [SettingsTab.providers, .shortcuts, .providers, .general] {
            bench.navigation.select(tab)
            let end = ContinuousClock.now + .milliseconds(300)
            while ContinuousClock.now < end {
                #expect(bench.items == items)
                #expect(abs(bench.drawnEdge - edge) < 1)
                try await Task.sleep(for: .milliseconds(5))
            }
        }
        bench.window.close()
    }

    @Test("What is in it is as tall as the system's own, with room in it for its words")
    func size() throws {
        #expect(SettingsRowMetrics.toolbarHeight == 36)
        let services = AppServices.makePreviewServices()
        let menu     = NSHostingView(rootView: SettingsScopeMenu(services: services, navigation: SettingsNavigation())).fittingSize
        let words    = NSHostingView(rootView: Text("This Mac").font(.system(size: 13)).fixedSize()).fittingSize
        #expect(menu.height == 36)
        // The icon, the arrows and the gaps are between the two margins too.
        #expect(menu.width >= words.width + 2 * 14 + 20)
        for button in [
            NSHostingView(rootView: AnyView(ProviderRefreshButton(isBusy: false) {})),
            NSHostingView(rootView: AnyView(ShortcutsResetButton(isEnabled: true) {})),
        ] {
            #expect(button.fittingSize == CGSize(width: 36, height: 36))
        }
    }
}
#endif
