import Foundation

/// A package that comes inside the app, whose license asks for its notice in every copy.
nonisolated enum ThirdPartyLicense: String, Sendable, CaseIterable, Identifiable {

    case swiftTerm = "SwiftTerm"
    case sparkle   = "Sparkle"

    var id: Self { self }

    var license: String { "MIT License" }

    var repository: URL? {
        switch self {
        case .swiftTerm: URL(string: "https://github.com/migueldeicaza/SwiftTerm")
        case .sparkle:   URL(string: "https://github.com/sparkle-project/Sparkle")
        }
    }

    /// The `LICENSE` of the version the app is built with, word for word: it is copied again when that version
    /// changes. Nil for a bundle without it.
    @concurrent
    func text() async -> String? {
        guard let file = Bundle.main.url(forResource: "\(rawValue)-LICENSE", withExtension: "txt") else { return nil }

        return try? String(contentsOf: file, encoding: .utf8)
    }
}
