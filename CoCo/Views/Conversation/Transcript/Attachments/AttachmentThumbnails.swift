#if os(macOS)
import AppKit
import ImageIO
import os
import QuickLookThumbnailing

/// AttachmentThumbnails makes the small pictures of the files a message attached (`AttachmentShelf`), and of the
/// pictures a tool line shows (`ToolPicturesView`), and keeps them, so a row shown again, or drawn by a recycled view,
/// has its pictures at once. A tool line's picture is its stored bytes, decoded and reduced to its size off the main
/// thread; bytes that do not decode have no picture.
///
/// Quick Look makes each picture on this Mac, a PDF's from its first page, out of the app's process and apart from
/// the main thread; nothing is sent anywhere. A picture is asked for once at a size: whoever asks meanwhile is told
/// with the first, when it is ready. A file Quick Look cannot draw has no picture, and its tile keeps its quiet ground.
///
/// The app makes one (`controller.thumbnails`) and the transcript hands it to its rows. The pictures sit in a
/// cache held to a budget of memory, never to a count of them: each costs its bytes, the cache gives up the oldest
/// when the budget is spent, and `purge` empties it when a conversation is left or the Mac is short of memory. A
/// request nobody waits for any more, because its row scrolled away or was reused, is cancelled (`cancel(owner:)`).
@MainActor
final class AttachmentThumbnails {

    /// Pictures are drawn at twice their size in points, for the Mac's Retina screens.
    nonisolated static let scale: CGFloat = 2

    /// The memory the pictures may use, in bytes: a sixty-fourth of the Mac's, between 32 MB and 256 MB.
    nonisolated static func costLimit(physicalMemory: UInt64 = ProcessInfo.processInfo.physicalMemory) -> Int {
        Int(min(max(physicalMemory / 64, 32 << 20), 256 << 20))
    }

    private nonisolated static let log = Logger(subsystem: "app.coco", category: "AttachmentThumbnails")

    /// One picture being made, and who waits for it.
    private struct Request {
        let task   : Task<Void, Never>
        var waiters: [Waiter]
    }

    private struct Waiter {
        let owner: ObjectIdentifier
        let ready: () -> Void
    }

    private let pictures = NSCache<NSString, NSImage>()
    private var requests: [NSString: Request] = [:]

    /// Empties the cache when the system warns that memory is short. It lives as long as this object, which the app keeps.
    private var pressure: DispatchSourceMemoryPressure?

    init(costLimit: Int = AttachmentThumbnails.costLimit()) {
        pictures.totalCostLimit = costLimit
        let source = DispatchSource.makeMemoryPressureSource(eventMask: [.warning, .critical], queue: .main)
        source.setEventHandler { [weak self] in
            MainActor.assumeIsolated { self?.purge() }
        }
        source.resume()
        pressure = source
    }

    /// The picture of the file at `url` at `size` in points, when it is made; nil until then, and `ready` runs once
    /// it is, unless `owner` cancels first. Nothing is made for a size already asked for and still on its way.
    func picture(
        of url : URL,
        size   : CGSize,
        owner  : AnyObject,
        ready  : @escaping () -> Void
    ) -> NSImage? {
        picture(
            forKey: Self.key(url, size),
            owner : owner,
            ready : ready
        ) { await Self.make(url, size: size) }
    }

    /// The picture `data` holds, reduced to fit `size` in points, as `picture(of:size:owner:ready:)` makes a file's.
    /// `id` names the bytes (`ToolPicturesView.id(of:)`), so the same picture shown again is not decoded again.
    func picture(
        of data: Data,
        id     : String,
        size   : CGSize,
        owner  : AnyObject,
        ready  : @escaping () -> Void
    ) -> NSImage? {
        picture(
            forKey: Self.key(id, size),
            owner : owner,
            ready : ready
        ) { await Self.reduce(data, size: size) }
    }

    /// The picture of `data` named `id` already made at `size`, or nil, without asking for one.
    func made(
        ofPicture id: String,
        size        : CGSize
    ) -> NSImage? {
        pictures.object(forKey: Self.key(id, size))
    }

    private func picture(
        forKey key: NSString,
        owner     : AnyObject,
        ready     : @escaping () -> Void,
        make      : @escaping @Sendable () async -> CGImage?
    ) -> NSImage? {
        if let picture = pictures.object(forKey: key) { return picture }

        let waiter = Waiter(owner: ObjectIdentifier(owner), ready: ready)
        if requests[key] != nil {
            requests[key]?.waiters.append(waiter)
            return nil
        }
        let task = Task { [weak self] in
            let made = await make()
            guard !Task.isCancelled, let self else { return }
            if let made { keep(made, forKey: key) }
            for waiter in requests.removeValue(forKey: key)?.waiters ?? [] { waiter.ready() }
        }
        requests[key] = Request(task: task, waiters: [waiter])
        return nil
    }

    /// Keeps `image` as the picture of the file at `url` at `size`. It costs its bytes, so a few large pictures weigh
    /// what many small ones do against the budget.
    func keep(_ image: CGImage, of url: URL, size: CGSize) {
        keep(image, forKey: Self.key(url, size))
    }

    private func keep(_ image: CGImage, forKey key: NSString) {
        pictures.setObject(NSImage(cgImage: image, size: .zero), forKey: key, cost: image.bytesPerRow * image.height)
    }

    /// How many pictures are being made, which a test reads.
    var pendingCount: Int { requests.count }

    /// The picture already made of the file at `url` at `size`, or nil, without asking for one.
    func made(
        of url: URL,
        size  : CGSize
    ) -> NSImage? {
        pictures.object(forKey: Self.key(url, size))
    }

    /// Stops `owner` waiting for any picture; a picture nobody else waits for stops being made.
    func cancel(owner: AnyObject) {
        let owner = ObjectIdentifier(owner)
        for key in Array(requests.keys) {
            requests[key]?.waiters.removeAll { $0.owner == owner }
            if requests[key]?.waiters.isEmpty == true {
                requests.removeValue(forKey: key)?.task.cancel()
            }
        }
    }

    /// Drops every picture made, as when the conversation they belong to is left. Requests on their way go on.
    func purge() {
        pictures.removeAllObjects()
    }

    private static func key(_ url: URL, _ size: CGSize) -> NSString {
        "\(url.path(percentEncoded: false))|\(Int(size.width))x\(Int(size.height))" as NSString
    }

    // Not a path: a path is absolute, so the two kinds of key never meet.
    private static func key(_ id: String, _ size: CGSize) -> NSString {
        "picture:\(id)|\(Int(size.width))x\(Int(size.height))" as NSString
    }

    /// The picture `data` holds, its long edge at most `size`'s at `scale`, never enlarged; nil when it does not decode.
    @concurrent
    nonisolated static func reduce(
        _ data: Data,
        size  : CGSize
    ) async -> CGImage? {
        let longest = Int((max(size.width, size.height) * scale).rounded(.up))
        guard longest > 0,
              let source = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary)
        else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform  : true,
            kCGImageSourceShouldCacheImmediately        : true,
            kCGImageSourceThumbnailMaxPixelSize         : longest,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }

    /// Quick Look's thumbnail of the file at `url`, fitting `size` with its proportions kept; nil when it has none or
    /// when the task is cancelled, which cancels Quick Look's request too.
    private nonisolated static func make(
        _ url: URL,
        size : CGSize
    ) async -> CGImage? {
        // The request is only read by the generator and cancelled once, so sharing it with the cancel handler is safe.
        nonisolated(unsafe) let request = QLThumbnailGenerator.Request(fileAt: url, size: size, scale: scale, representationTypes: .thumbnail)
        return await withTaskCancellationHandler { () async -> CGImage? in
            do {
                return try await QLThumbnailGenerator.shared.generateBestRepresentation(for: request).cgImage
            } catch is CancellationError {
                return nil
            } catch {
                // Quick Look has no picture of some files; the tile keeps its quiet ground.
                log.info("no thumbnail: \(error.localizedDescription, privacy: .public)")
                return nil
            }
        } onCancel: {
            QLThumbnailGenerator.shared.cancel(request)
        }
    }
}
#endif
