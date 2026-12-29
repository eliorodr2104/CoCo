import SwiftUI
import Testing
@testable import CoCo

@MainActor
@Suite("Sidebar ink")
struct SidebarInkTests {

    private nonisolated static let schemes: [ColorScheme] = [.light, .dark]

    @Test("Every word of a row can be read, open or not", arguments: CoCoTheme.allCases, schemes)
    func rows(theme: CoCoTheme, scheme: ColorScheme) {
        let states = SidebarThreadStatus.allCases.filter { $0.caption != nil }.map { ("\($0)", $0.color(in: theme)) }
        let signs  = [SidebarReach.unread, .working, .waiting, .failed].map { ("\($0)", $0.color(in: theme)) }
        for name in [theme.surfaceColorName, theme.groundColorName] {
            let plain = rgb(Color(name), in: scheme)
            for (fill, ground) in [("plain", plain), ("open", blend(.primary.opacity(SidebarInk.selectedFill), over: plain, in: scheme))] {
                #expect(contrast(blend(SidebarInk.quiet, over: ground, in: scheme), ground) >= 4.5, "\(theme.title) \(scheme) quiet on \(fill) \(name)")
                #expect(contrast(blend(SidebarInk.subtitle, over: ground, in: scheme), ground) >= 4.5, "\(theme.title) \(scheme) subtitle on \(fill) \(name)")
                for (word, color) in states + signs {
                    let ratio = contrast(rgb(SidebarInk.row(color, in: scheme, on: theme), in: scheme), ground)
                    #expect(ratio >= 4.5, "\(theme.title) \(scheme) \(word) on \(fill) \(name): \(ratio)")
                }
            }
        }
    }

    @Test("The note over the list can be read on its own colour", arguments: CoCoTheme.allCases, schemes)
    func waitingNote(theme: CoCoTheme, scheme: ColorScheme) {
        for name in [theme.surfaceColorName, theme.groundColorName] {
            let ground = blend(.orange.opacity(0.14), over: rgb(Color(name), in: scheme), in: scheme)
            #expect(contrast(rgb(Color.orange.legible(in: scheme, on: theme, tint: 0.14), in: scheme), ground) >= 4.5)
            #expect(contrast(blend(SidebarInk.quiet, over: ground, in: scheme), ground) >= 4.5, "\(theme.title) \(scheme)")
        }
    }

    // Measured here on its own, and not with what the app measures with.

    private func resolved(_ color: Color, in scheme: ColorScheme) -> Color.Resolved {
        var environment = EnvironmentValues()
        environment.colorScheme = scheme
        return color.resolve(in: environment)
    }

    private func rgb(_ color: Color, in scheme: ColorScheme) -> [Double] {
        let color = resolved(color, in: scheme)
        return [color.red, color.green, color.blue].map(Double.init)
    }

    private func blend(_ color: Color, over ground: [Double], in scheme: ColorScheme) -> [Double] {
        let opacity = Double(resolved(color, in: scheme).opacity)
        return zip(rgb(color, in: scheme), ground).map { $0 * opacity + $1 * (1 - opacity) }
    }

    private func contrast(_ one: [Double], _ two: [Double]) -> Double {
        let lights = [one, two].map { color in
            let linear = color.map { $0 <= 0.04045 ? $0 / 12.92 : pow(($0 + 0.055) / 1.055, 2.4) }
            return 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2] + 0.05
        }
        return max(lights[0], lights[1]) / min(lights[0], lights[1])
    }
}
