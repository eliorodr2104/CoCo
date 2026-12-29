import Foundation

/// A package that comes inside the app, whose license asks for its notice in every copy.
nonisolated enum ThirdPartyLicense: String, Sendable, CaseIterable, Identifiable {

    case swiftTerm        = "SwiftTerm"
    case sparkle          = "Sparkle"
    case codeEditTextView = "CodeEditTextView"
    case swiftTreeSitter  = "SwiftTreeSitter"
    case treeSitter       = "tree-sitter"
    case treeSitterSwift  = "tree-sitter-swift"
    case treeSitterC      = "tree-sitter-c"
    case treeSitterJSON   = "tree-sitter-json"
    /// A few of its files are part of tree-sitter.
    case icu              = "ICU"
    case textStory        = "TextStory"
    case rearrange        = "Rearrange"
    case swiftCollections = "swift-collections"
    /// Some of the logos of languages.
    case devicon          = "Devicon"

    var id: Self { self }

    var license: String {
        switch self {
        case .swiftTerm, .sparkle, .codeEditTextView, .devicon           : "MIT License"
        case .treeSitter, .treeSitterSwift, .treeSitterC, .treeSitterJSON: "MIT License"
        case .swiftTreeSitter, .textStory, .rearrange                    : "BSD 3-Clause License"
        case .icu                                                        : "Unicode License"
        case .swiftCollections                                           : "Apache License 2.0"
        }
    }

    var repository: URL? {
        switch self {
        case .swiftTerm       : URL(string: "https://github.com/migueldeicaza/SwiftTerm")
        case .sparkle         : URL(string: "https://github.com/sparkle-project/Sparkle")
        case .codeEditTextView: URL(string: "https://github.com/CodeEditApp/CodeEditTextView")
        case .swiftTreeSitter : URL(string: "https://github.com/tree-sitter/swift-tree-sitter")
        case .treeSitter      : URL(string: "https://github.com/tree-sitter/tree-sitter")
        case .treeSitterSwift : URL(string: "https://github.com/alex-pinkus/tree-sitter-swift")
        case .treeSitterC     : URL(string: "https://github.com/tree-sitter/tree-sitter-c")
        case .treeSitterJSON  : URL(string: "https://github.com/tree-sitter/tree-sitter-json")
        case .icu             : URL(string: "https://github.com/unicode-org/icu")
        case .textStory       : URL(string: "https://github.com/ChimeHQ/TextStory")
        case .rearrange       : URL(string: "https://github.com/ChimeHQ/Rearrange")
        case .swiftCollections: URL(string: "https://github.com/apple/swift-collections")
        case .devicon         : URL(string: "https://github.com/devicons/devicon")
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
