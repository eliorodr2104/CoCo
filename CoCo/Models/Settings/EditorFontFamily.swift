#if os(macOS)
import AppKit

/// Monospaced families offered for CoCo's editor and code text. Families that are not installed
/// resolve to the system monospaced font.
nonisolated enum EditorFontFamily: String, CaseIterable, Sendable, Codable, Identifiable {

    case sfMono
    case menlo
    case monaco
    case jetBrainsMono
    case firaCode
    case courierNew

    var id: String { rawValue }

    var title: String {
        switch self {
        case .sfMono:        "SF Mono"
        case .menlo:         "Menlo"
        case .monaco:        "Monaco"
        case .jetBrainsMono: "JetBrains Mono"
        case .firaCode:      "Fira Code"
        case .courierNew:    "Courier New"
        }
    }

    /// `nil` for the system monospaced font, which has no public PostScript name.
    private var postScriptName: String? {
        switch self {
        case .sfMono:        nil
        case .menlo:         "Menlo-Regular"
        case .monaco:        "Monaco"
        case .jetBrainsMono: "JetBrainsMono-Regular"
        case .firaCode:      "FiraCode-Regular"
        case .courierNew:    "CourierNewPSMT"
        }
    }

    var isInstalled: Bool {
        postScriptName.map { NSFont(name: $0, size: 12) != nil } ?? true
    }

    func nsFont(size: CGFloat) -> NSFont {
        postScriptName.flatMap { NSFont(name: $0, size: size) }
            ?? .monospacedSystemFont(ofSize: size, weight: .regular)
    }
}
#endif
