import CoreGraphics

/// A feature drawn with a handful of rounded blocks. Every sketch has as many of them, in an order of their own, so going
/// from one feature to the next moves the same blocks to new places instead of changing the picture.
nonisolated struct HighlightSketch: Equatable, Sendable {

    enum Ink: Equatable, Sendable {
        /// Only its words are drawn.
        case none
        case card
        case raised
        case line
        case accent
        case accentWash
    }

    struct Block: Equatable, Sendable {

        var frame  : CGRect
        var radius : CGFloat = 6
        var ink    : Ink     = .none
        var symbol : String?
        var text   : String?
        var isQuiet = false
        /// Words begin at the block's leading edge, or are in its middle.
        var isCentered = false

        /// Waits in the middle of the canvas for a sketch that needs it.
        static let spare = Block(frame: CGRect(x: HighlightSketch.size.width / 2, y: HighlightSketch.size.height / 2, width: 1, height: 1))
    }

    static let size  = CGSize(width: 420, height: 200)
    static let count = 16

    let blocks: [Block]

    init(_ blocks: [Block]) {
        let spares = max(Self.count - blocks.count, 0)
        self.blocks = Array(blocks.prefix(Self.count)) + Array(repeating: .spare, count: spares)
    }

    private static func block(
        _ x       : CGFloat,
        _ y       : CGFloat,
        _ width   : CGFloat,
        _ height  : CGFloat,
        radius    : CGFloat = 6,
        _ ink     : Ink     = .none,
        symbol    : String? = nil,
        text      : String? = nil,
        isQuiet   : Bool    = false,
        isCentered: Bool    = false
    ) -> Block {
        Block(
            frame     : CGRect(x: x, y: y, width: width, height: height),
            radius    : radius,
            ink       : ink,
            symbol    : symbol,
            text      : text,
            isQuiet   : isQuiet,
            isCentered: isCentered
        )
    }

    static let livePlan = HighlightSketch([
        block(50, 8, 320, 184, radius: 14, .card),
        block(79, 42, 2, 72, radius: 1, .accent),
        block(79, 114, 2, 42, radius: 1, .line),
        block(71, 26, 18, 18, radius: 9, .accent, symbol: "checkmark"),
        block(71, 66, 18, 18, radius: 9, .accent, symbol: "checkmark"),
        block(66, 101, 28, 28, radius: 14, .accentWash),
        block(74, 109, 12, 12, radius: 6, .accent),
        block(71, 148, 18, 18, radius: 9, .raised),
        block(106, 24, 200, 22, text: "Read the failing test", isQuiet: true),
        block(106, 64, 200, 22, text: "Fix the parser", isQuiet: true),
        block(106, 104, 200, 22, text: "Run the suite"),
        block(106, 146, 200, 22, text: "Update the docs", isQuiet: true),
        block(300, 22, 54, 24, radius: 12, .accentWash, text: "2 of 4", isCentered: true),
    ])

    static let questionCard = HighlightSketch([
        block(50, 8, 320, 184, radius: 14, .card),
        block(66, 88, 288, 32, radius: 9, .accentWash),
        block(66, 50, 288, 32, radius: 9, .raised),
        block(76, 57, 18, 18, radius: 9, .raised),
        block(76, 95, 18, 18, radius: 9, .accent, symbol: "checkmark"),
        block(66, 126, 288, 32, radius: 9, .raised),
        block(76, 133, 18, 18, radius: 9, .raised),
        .spare,
        block(66, 18, 280, 24, text: "Where should the cache live?"),
        block(104, 55, 220, 22, text: "In memory", isQuiet: true),
        block(104, 93, 220, 22, text: "On disk, per project"),
        block(104, 131, 220, 22, text: "Other…", isQuiet: true),
        block(284, 162, 70, 24, radius: 12, .accent, text: "Answer", isCentered: true),
    ])

    static let permissionPicker = HighlightSketch([
        block(90, 6, 240, 144, radius: 14, .card),
        block(98, 46, 224, 30, radius: 8, .accentWash),
        block(150, 158, 120, 34, radius: 17, .card),
        block(108, 20, 18, 18, symbol: "hand.raised"),
        block(108, 52, 18, 18, symbol: "pencil.line"),
        block(108, 86, 18, 18, symbol: "list.bullet.indent"),
        block(164, 166, 18, 18, symbol: "pencil.line"),
        block(108, 120, 18, 18, symbol: "exclamationmark.shield"),
        block(136, 18, 150, 22, text: "Ask first", isQuiet: true),
        block(136, 50, 150, 22, text: "Accept edits"),
        block(136, 84, 150, 22, text: "Plan", isQuiet: true),
        block(136, 118, 150, 22, text: "Don’t ask", isQuiet: true),
        block(296, 52, 18, 18, radius: 9, .accent, symbol: "checkmark"),
        block(188, 164, 76, 22, text: "Edits"),
    ])

    static let commands = HighlightSketch([
        block(60, 6, 300, 132, radius: 14, .card),
        block(68, 14, 284, 34, radius: 9, .accentWash),
        block(60, 148, 300, 44, radius: 16, .card),
        block(80, 22, 18, 18, symbol: "sparkles"),
        block(80, 62, 18, 18, symbol: "clock.arrow.circlepath"),
        block(80, 102, 18, 18, symbol: "slider.horizontal.3"),
        block(107, 160, 2, 20, radius: 1, .accent),
        block(324, 159, 24, 22, radius: 11, .accent, symbol: "arrow.up"),
        block(108, 20, 100, 22, text: "/review"),
        block(108, 60, 100, 22, text: "/resume", isQuiet: true),
        block(108, 100, 100, 22, text: "/remember", isQuiet: true),
        block(78, 159, 40, 22, text: "/re"),
        block(296, 20, 46, 22, radius: 6, .raised, text: "Skill", isCentered: true),
        block(286, 60, 56, 22, radius: 6, .raised, text: "Session", isQuiet: true, isCentered: true),
        block(286, 100, 56, 22, radius: 6, .raised, text: "General", isQuiet: true, isCentered: true),
    ])

    static let apiProfiles = HighlightSketch([
        block(24, 34, 132, 44, radius: 12, .card),
        block(156, 55, 54, 2, radius: 1, .accent),
        block(156, 143, 54, 2, radius: 1, .accent),
        block(24, 122, 132, 44, radius: 12, .card),
        block(36, 47, 18, 18, symbol: "terminal"),
        block(36, 135, 18, 18, symbol: "terminal"),
        block(209, 28, 2, 146, radius: 1, .accent),
        block(210, 99, 46, 2, radius: 1, .accent),
        block(62, 45, 90, 22, text: "Claude Code"),
        block(62, 133, 90, 22, text: "Codex"),
        block(256, 76, 140, 48, radius: 12, .accentWash),
        block(270, 89, 120, 22, text: "OpenRouter"),
        block(256, 14, 140, 48, radius: 12, .card),
        block(270, 27, 120, 22, text: "Ollama", isQuiet: true),
        block(256, 138, 140, 48, radius: 12, .card),
        block(270, 151, 120, 22, text: "Your server", isQuiet: true),
    ])

    /// The frames in a second of three things, before and now, as README has them: two points each.
    static let frameRate = HighlightSketch([
        block(134, 22, 100, 10, radius: 5, .raised),
        block(134, 36, 204, 18, radius: 9, .accent),
        block(134, 80, 108, 10, radius: 5, .raised),
        block(134, 94, 194, 18, radius: 9, .accent),
        block(134, 138, 152, 10, radius: 5, .raised),
        block(134, 152, 198, 18, radius: 9, .accent),
        block(374, 14, 1, 168, radius: 0, .line),
        block(348, 182, 54, 16, text: "120 Hz", isQuiet: true, isCentered: true),
        block(20, 34, 106, 22, text: "Diff scroll"),
        block(20, 92, 106, 22, text: "Details"),
        block(20, 150, 106, 22, text: "Open a diff"),
        block(344, 34, 30, 22, text: "102"),
        block(334, 92, 30, 22, text: "97"),
        block(338, 150, 30, 22, text: "99"),
    ])
}
