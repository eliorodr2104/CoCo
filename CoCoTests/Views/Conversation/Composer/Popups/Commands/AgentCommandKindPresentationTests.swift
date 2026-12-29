#if os(macOS)
import AppKit
import SwiftUI
import Testing
@testable import CoCo

@MainActor
struct AgentCommandKindPresentationTests {

    @Test("Every kind has an icon of the system, that is read on its own badge in all themes", arguments: AgentCommandKind.allCases)
    func isReadable(kind: AgentCommandKind) {
        #expect(NSImage(systemSymbolName: kind.symbolName, accessibilityDescription: nil) != nil)
        for scheme in [ColorScheme.light, .dark] {
            var environment = EnvironmentValues()
            environment.colorScheme = scheme
            let ink = kind.color(in: scheme).resolve(in: environment)
            for theme in CoCoTheme.allCases {
                for name in [theme.surfaceColorName, theme.groundColorName] {
                    // Under the highlight, where there is the least of it.
                    let ground = Color.primary.opacity(SidebarInk.selectedFill).resolve(in: environment)
                        .over(Color(name).resolve(in: environment))
                    let ratio = ink.contrast(with: ink.over(ground, opacity: 0.13))
                    #expect(ratio >= 4.5, "\(kind) \(theme) \(scheme) \(name) \(ratio)")
                }
            }
        }
    }
}
#endif
