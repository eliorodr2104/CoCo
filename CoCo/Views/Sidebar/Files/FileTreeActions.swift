#if os(macOS)
import Darwin
import Foundation

/// What the file tree's menu does on disk. Nothing here ever writes over what is there.
nonisolated enum FileTreeActions {

    static func validated(_ name: String) throws(FileTreeActionError) -> String {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, name != ".", name != "..", !name.contains("/"), !name.contains("\0") else { throw .badName }
        return name
    }

    static func newFile(named name: String, in folder: URL) throws(FileTreeActionError) -> URL {
        let url = try free(name, in: folder)
        do { try Data().write(to: url, options: .withoutOverwriting) } catch { throw .failed(error.localizedDescription) }
        return url
    }

    static func newFolder(named name: String, in folder: URL) throws(FileTreeActionError) -> URL {
        let url = try free(name, in: folder)
        do {
            try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false)
        } catch {
            throw .failed(error.localizedDescription)
        }
        return url
    }

    /// In one step, and refused where the new name is taken.
    static func rename(_ url: URL, to name: String) throws(FileTreeActionError) -> URL {
        let name = try validated(name)
        let old  = url.lastPathComponent
        let new  = url.deletingLastPathComponent().appending(path: name)
        guard name != old else { return url }

        let from = url.path(percentEncoded: false).trimmingSuffix("/")
        let to   = new.path(percentEncoded: false).trimmingSuffix("/")
        // Only the case changes: on most disks that name is "taken", by the file itself.
        let flags = name.lowercased() == old.lowercased() ? 0 : UInt32(RENAME_EXCL)
        guard renamex_np(from, to, flags) == 0 else {
            throw errno == EEXIST ? .exists(name) : .failed(String(cString: strerror(errno)))
        }
        return new
    }

    /// Beside the original, as "Name copy.ext", "Name copy 2.ext" and so on.
    @concurrent
    static func duplicate(_ url: URL, isFolder: Bool) async throws(FileTreeActionError) -> URL {
        let name   = url.lastPathComponent as NSString
        let suffix = isFolder || name.pathExtension.isEmpty ? "" : ".\(name.pathExtension)"
        let stem   = suffix.isEmpty ? name as String : name.deletingPathExtension
        let folder = url.deletingLastPathComponent()
        var number = 1
        var copy   = folder.appending(path: "\(stem) copy\(suffix)")
        while isTaken(copy) {
            number += 1
            copy    = folder.appending(path: "\(stem) copy \(number)\(suffix)")
        }
        // It does not write over one that came in between.
        do { try FileManager.default.copyItem(at: url, to: copy) } catch { throw .failed(error.localizedDescription) }
        return copy
    }

    /// Gives where it is in the Trash.
    @concurrent
    @discardableResult
    static func trash(_ url: URL) async throws(FileTreeActionError) -> URL? {
        do {
            var resting: NSURL?
            try FileManager.default.trashItem(at: url, resultingItemURL: &resting)
            return resting as URL?
        } catch {
            throw .failed(error.localizedDescription)
        }
    }

    /// Whether putting it in the Trash is asked about first: all but an empty file.
    static func needsConfirmation(_ url: URL, isFolder: Bool) -> Bool {
        isFolder || (try? FileManager.default.attributesOfItem(atPath: url.path(percentEncoded: false))[.size] as? Int) != 0
    }

    static func relativePath(of path: String, in root: String) -> String {
        path.hasPrefix("\(root)/") ? String(path.dropFirst(root.count + 1)) : path
    }

    /// The workspace or project of the root, or else of a folder right in it. A workspace goes first.
    @concurrent
    static func xcodeProject(in root: URL) async -> URL? {
        let top = contents(of: root)
        if let found = project(among: top) { return found }

        return top.filter { $0.hasDirectoryPath }.lazy.compactMap { project(among: contents(of: $0)) }.first
    }

    private static func contents(of folder: URL) -> [URL] {
        let all = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)
        return (all ?? []).sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    private static func project(among urls: [URL]) -> URL? {
        urls.first { $0.pathExtension == "xcworkspace" } ?? urls.first { $0.pathExtension == "xcodeproj" }
    }

    /// A link that leads nowhere takes its name too.
    private static func isTaken(_ url: URL) -> Bool {
        (try? FileManager.default.attributesOfItem(atPath: url.path(percentEncoded: false).trimmingSuffix("/"))) != nil
    }

    private static func free(_ name: String, in folder: URL) throws(FileTreeActionError) -> URL {
        let name = try validated(name)
        let url  = folder.appending(path: name)
        guard !isTaken(url) else { throw .exists(name) }
        return url
    }
}

private extension String {

    nonisolated func trimmingSuffix(_ suffix: String) -> String {
        hasSuffix(suffix) && count > suffix.count ? String(dropLast(suffix.count)) : self
    }
}
#endif
