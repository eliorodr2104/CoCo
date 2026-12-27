#if os(macOS)
import AppKit

extension NSTextStorage {

    /// The text as it is now, for whoever keeps it or reads it elsewhere. What `string` gives goes on sharing its characters
    /// with the storage: some later edits change them there as well, or leave none to read, which ends the app.
    var snapshot: String { mutableString.substring(from: 0) }
}
#endif
