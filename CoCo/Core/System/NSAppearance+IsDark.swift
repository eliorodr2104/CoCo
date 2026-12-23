#if os(macOS)
import AppKit

nonisolated extension NSAppearance {

    var isDark: Bool {
        bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
    }
}
#endif
