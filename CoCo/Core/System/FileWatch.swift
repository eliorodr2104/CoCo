#if os(macOS)
import Foundation

/// Has the system tell when a file or a folder changes, for as long as this is kept. The file is opened for its events
/// only, which leaves no way to read what is in it.
nonisolated final class FileWatch: Sendable {

    private let source: any DispatchSourceFileSystemObject

    /// Nil when there is nothing at `url`. One that is replaced by another file is to be watched anew.
    init?(
        _ url   : URL,
        onChange: @escaping @Sendable () -> Void
    ) {
        let descriptor = open(url.path(percentEncoded: false), O_EVTONLY | O_CLOEXEC)
        guard descriptor >= 0 else { return nil }

        source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: descriptor,
            eventMask     : [.write, .extend, .attrib, .delete, .rename],
            queue         : .global(qos: .utility)
        )
        source.setEventHandler(handler: onChange)
        source.setCancelHandler { close(descriptor) }
        source.activate()
    }

    deinit {
        source.cancel()
    }
}
#endif
