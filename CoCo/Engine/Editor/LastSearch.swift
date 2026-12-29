#if os(macOS)
import Foundation

/// What was looked for last in a project, for the next of its files and the next launch.
///
/// It is read once, as it is made. It is written once nothing was typed for a moment, or at once with `save`.
@MainActor
final class LastSearch {

    private(set) var query: TextQuery

    private let key     : String
    private let defaults: UserDefaults?
    private var isSaved = true

    private lazy var saver = SaveScheduler { [weak self] in self?.save() }

    /// Without defaults it is only known until the app quits.
    init(folder: URL, defaults: UserDefaults? = nil) {
        var path = folder.standardizedFileURL.path(percentEncoded: false)
        // The same folder may be given with it and without.
        if path.count > 1, path.hasSuffix("/") { path.removeLast() }
        key           = "editor.lastSearch:\(path)"
        self.defaults = defaults
        query         = defaults?.data(forKey: key).flatMap { try? JSONDecoder().decode(TextQuery.self, from: $0) } ?? TextQuery()
    }

    func note(_ query: TextQuery) {
        guard query != self.query else { return }

        self.query = query
        guard defaults != nil else { return }

        isSaved = false
        saver.noteChange()
    }

    /// Writes what is not written yet.
    func save() {
        guard !isSaved, let data = try? JSONEncoder().encode(query) else { return }

        defaults?.set(data, forKey: key)
        isSaved = true
    }
}
#endif
