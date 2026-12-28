import Foundation
@testable import CoCo

/// A text and what is selected in it, which `‹` and `›` are around, or `|` is at.
struct MarkedPage: Equatable {

    let text      : String
    let selections: [NSRange]

    init(_ marked: String) {
        var text = "", selections: [NSRange] = [], start = 0
        for character in marked {
            switch character {
            case "‹": start = text.utf16.count
            case "›": selections.append(NSRange(location: start, length: text.utf16.count - start))
            case "|": selections.append(NSRange(location: text.utf16.count, length: 0))
            default : text.append(character)
            }
        }
        self.init(text: text, selections: selections)
    }

    init(text: String, selections: [NSRange]) {
        self.text       = text
        self.selections = selections
    }

    /// With what is selected then, or the same words as before.
    func after(_ edits: [TextEdit], selecting selections: [NSRange]? = nil) -> MarkedPage {
        let changed = NSMutableString(string: text)
        for edit in edits.reversed() { changed.replaceCharacters(in: edit.range, with: edit.text) }
        return MarkedPage(text: changed as String, selections: selections ?? self.selections.map { $0.selectionMoved(over: edits, of: text as NSString) })
    }
}
