#if os(macOS)
import Foundation

/// Which version of an agent is installed, told by where it is: looking for agents starts none of them.
nonisolated enum ProviderVersion {

    /// Nil when the place does not tell. A number in the path that could be another program's is not taken for it.
    static func installed(at path: String) -> String? {
        let parts = URL(filePath: path).resolvingSymlinksInPath().pathComponents

        // npm: the package says so itself.
        if let modules = parts.lastIndex(of: "node_modules"), modules + 1 < parts.count {
            let last    = modules + (parts[modules + 1].hasPrefix("@") ? 2 : 1)
            let package = parts.prefix(last + 1).dropFirst().map { "/" + $0 }.joined() + "/package.json"
            return manifestVersion(at: package)
        }
        // Homebrew: `Cellar/name/1.2.3/…` and `Caskroom/name/1.2.3,build/…`.
        if let shelf = parts.lastIndex(where: { $0 == "Cellar" || $0 == "Caskroom" }), shelf + 2 < parts.count {
            return number(in: parts[shelf + 2])
        }
        // Claude's own installer: the file is named after its version.
        return parts.last.flatMap(number)
    }

    private static func manifestVersion(at path: String) -> String? {
        struct Manifest: Decodable { let version: String }

        guard let data = try? Data(contentsOf: URL(filePath: path)),
              let manifest = try? JSONDecoder().decode(Manifest.self, from: data) else { return nil }

        return number(in: manifest.version)
    }

    private static func number(in text: String) -> String? {
        text.wholeMatch(of: /v?(\d+(?:\.\d+)+(?:-[0-9A-Za-z.]+)?)(?:[_+,].*)?/).map { String($0.1) }
    }
}
#endif
