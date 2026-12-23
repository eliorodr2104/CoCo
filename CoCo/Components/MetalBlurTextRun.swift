#if os(macOS)
import AppKit
import CoreText
import SwiftUI

/// A stretch of a `MetalBlurText` with a font and a color of its own.
struct MetalBlurTextRun: Equatable {

    let text : String
    let font : NSFont
    let color: Color
    /// Space between it and the run before.
    var gap  : CGFloat = 0

    /// The texts of `runs` that fit in `width` together. A run that needs less than an even share is whole,
    /// what it leaves goes to the longer ones, and those end in an ellipsis.
    static func texts(
        of runs : [MetalBlurTextRun],
        in width: CGFloat
    ) -> [String] {
        let needs = runs.map { ($0.text as NSString).size(withAttributes: [.font: $0.font]).width }
        var texts = runs.map(\.text)
        var left  = width - runs.dropFirst().reduce(0) { $0 + $1.gap }
        let byShortest = runs.indices.sorted { needs[$0] < needs[$1] }
        for (place, index) in byShortest.enumerated() {
            let share = left / CGFloat(runs.count - place)
            if needs[index] > share {
                texts[index] = beginning(of: runs[index], in: share)
            }
            left -= min(needs[index], share)
        }
        return texts
    }

    private static func beginning(
        of run  : MetalBlurTextRun,
        in width: CGFloat
    ) -> String {
        let attributes: [NSAttributedString.Key: Any] = [.font: run.font]
        let ellipsis = "\u{2026}"
        let room     = width - (ellipsis as NSString).size(withAttributes: attributes).width
        guard room > 0 else { return ellipsis }

        let setter = CTTypesetterCreateWithAttributedString(NSAttributedString(string: run.text, attributes: attributes))
        let length = CTTypesetterSuggestClusterBreak(setter, 0, room)
        return (run.text as NSString).substring(to: length).trimmingCharacters(in: .whitespaces) + ellipsis
    }
}
#endif
