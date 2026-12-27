import Foundation

nonisolated extension [TextEdit] {

    /// One edit that does what they all do, with what is between them left as it is. They are in order and apart.
    func joined(in text: NSString) -> TextEdit {
        let start  = first?.range.location ?? 0
        let joined = NSMutableString()
        var place  = start
        for edit in self {
            joined.append(text.substring(with: NSRange(location: place, length: edit.range.location - place)))
            joined.append(edit.text)
            place = edit.range.upperBound
        }
        return TextEdit(range: NSRange(location: start, length: place - start), text: joined as String)
    }
}
