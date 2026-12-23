import Foundation

/// One run of an agent's command line tool.
nonisolated struct CLICommand: Sendable, Equatable {

    let executable : String
    let arguments  : [String]
    let directory  : String
    let environment: [String: String]
    /// What it reads from its standard input, which is empty otherwise.
    var input      : Data?
}
