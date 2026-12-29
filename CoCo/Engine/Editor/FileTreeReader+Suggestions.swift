import Foundation
import UniformTypeIdentifiers

/// What there is to open in a project nobody opened anything of yet.
nonisolated extension FileTreeReader {

    /// Where a person is likely to begin, in the order they are offered.
    private enum Entry: CaseIterable {

        case readme, package, app, main, index, workspace, project

        init?(_ name: String) {
            let name = name.lowercased() as NSString
            switch (name.deletingPathExtension, name.pathExtension) {
            case (_, "xcworkspace"): self = .workspace
            case (_, "xcodeproj")  : self = .project
            case ("readme", _)     : self = .readme
            case ("package", "swift"): self = .package
            case ("app", _)        : self = .app
            case ("main", _)       : self = .main
            case ("index", _)      : self = .index
            // `MyApp.swift`, as Xcode names it.
            case (let stem, "swift") where stem.hasSuffix("app"): self = .app
            default                : return nil
            }
        }
    }

    // ponytail: no more folders than these are read, down to `Sources/App/`. What is further in is found by typing.
    private static let suggestedFolders = 64
    private static let suggestedDepth   = 2

    /// The nearest of each kind of `Entry`, and then the files nearest to the top. Nothing hidden, nothing the editor has
    /// no text of, and nothing that leads out of the project.
    @concurrent
    static func suggestions(
        in folder: URL,
        limit    : Int
    ) async -> [ProjectFile] {
        guard let root = RealPath.of(folder.path(percentEncoded: false)) else { return [] }

        var entries: [Entry: FileTreeNode] = [:]
        var others : [FileTreeNode] = []
        var pending = [(path: root, depth: 0)]
        var next    = 0
        while next < min(pending.count, suggestedFolders) {
            guard !Task.isCancelled else { return [] }

            let (path, depth) = pending[next]
            next += 1
            for node in await children(of: path, in: root) ?? [] where !node.isHidden {
                let entry = Entry(node.name)
                if node.isFolder, !isXcodePackage(node.name) {
                    if depth < suggestedDepth { pending.append((node.path, depth + 1)) }
                } else if hasOwnApp(node.name) {
                    continue
                } else if let entry, entries[entry] == nil {
                    entries[entry] = node
                } else if !node.isFolder {
                    others.append(node)
                }
            }
        }

        var found: [ProjectFile] = []
        for node in Entry.allCases.compactMap({ entries[$0] }) + others where found.count < limit {
            // One file may be there by two names.
            guard let path = RealPath.of(node.path), RealPath.isInside(path, root),
                  !found.contains(where: { $0.path == path }) else { continue }

            found.append(ProjectFile(root: root, path: path))
        }
        return found
    }

    /// Whether this is a folder that Xcode opens as one thing.
    static func isXcodePackage(_ name: String) -> Bool {
        ["xcodeproj", "xcworkspace"].contains((name as NSString).pathExtension.lowercased())
    }

    /// Whether a file has nothing to read in it, by its name: a picture, a film, a PDF or an archive.
    static func hasOwnApp(_ name: String) -> Bool {
        let pathExtension = (name as NSString).pathExtension
        // The system takes TypeScript for films.
        guard !["ts", "mts"].contains(pathExtension.lowercased()),
              let type = UTType(filenameExtension: pathExtension), !type.conforms(to: .text) else { return false }

        return [UTType.image, .audiovisualContent, .pdf, .archive].contains(where: type.conforms)
    }
}
