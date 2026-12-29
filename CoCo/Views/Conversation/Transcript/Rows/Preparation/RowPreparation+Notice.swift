#if os(macOS)
import AppKit

nonisolated extension RowPreparation {

    /// The most characters shown of a notice. All of it is what is copied and spoken.
    private static let noticeLength = 160

    /// A tiny icon and a few words, or for another model the one that goes and the one that comes.
    static func notice(_ line: NoticeLine) -> PreparedText {
        guard case .model(let old, let new) = line.subject else {
            var block = PreparedBlock(kind: .notice(isChange: false))
            if let symbol = line.symbolName { block.append("\u{FFFC}", role: .notice, icon: .symbol(symbol)) }
            block.append(line.text.count > noticeLength ? line.text.prefix(noticeLength) + "…" : line.text, role: .notice)
            return PreparedText(blocks: [block])
        }

        var block = PreparedBlock(kind: .notice(isChange: true))
        block.append("\u{FFFC}", role: .notice, icon: icon(of: old))
        block.append(ModelInfo.displayName(for: old), role: .notice)
        block.append("\u{2003}→\u{2003}", role: .noticeArrow)
        block.append("\u{FFFC}", role: .noticeAccent, icon: icon(of: new))
        block.append(ModelInfo.displayName(for: new), role: .noticeName)
        return PreparedText(blocks: [block])
    }

    private static func icon(of model: String) -> RowIcon {
        ModelInfo.maker(of: model).map(RowIcon.logo) ?? .symbol("cpu")
    }
}
#endif
