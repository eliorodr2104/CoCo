import AppKit

/// A drag holding what a test put on a pasteboard of its own.
final class FakeDrag: NSObject, NSDraggingInfo {

    let draggingPasteboard: NSPasteboard

    var draggingDestinationWindow   : NSWindow?
    var draggingSourceOperationMask : NSDragOperation = .copy
    var draggingLocation            : NSPoint = .zero
    var draggedImageLocation        : NSPoint = .zero
    var draggedImage                : NSImage?
    var draggingSource              : Any?
    var draggingSequenceNumber      : Int = 0
    var draggingFormation           : NSDraggingFormation = .default
    var animatesToDestination       : Bool = false
    var numberOfValidItemsForDrop   : Int = 1
    var springLoadingHighlight      : NSSpringLoadingHighlight = .none

    init(_ pasteboard: NSPasteboard) {
        draggingPasteboard = pasteboard
    }

    func slideDraggedImage(to screenPoint: NSPoint) {}

    func enumerateDraggingItems(
        options      : NSDraggingItemEnumerationOptions,
        for view     : NSView?,
        classes      : [AnyClass],
        searchOptions: [NSPasteboard.ReadingOptionKey: Any],
        using block  : (NSDraggingItem, Int, UnsafeMutablePointer<ObjCBool>) -> Void
    ) {}

    func resetSpringLoading() {}
}
