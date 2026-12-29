import Foundation

/// Persists the settings of one API profile atomically as JSON only this account can read.
actor CLIProxyConfigurationFile {

    private var file: PreservedJSONFile

    private let fileURL: URL?

    init(fileURL: URL? = CoCoAppSupport.fileURL(named: APIProfileKind.cliProxy.fileName)) {
        self.fileURL = fileURL
        self.file = PreservedJSONFile(url: fileURL)
    }

    /// Where `kind` keeps its own, beside this one; nowhere when this one is kept nowhere.
    nonisolated func sibling(for kind: APIProfileKind) -> CLIProxyConfigurationFile {
        CLIProxyConfigurationFile(fileURL: fileURL?.deletingLastPathComponent().appending(path: kind.fileName))
    }

    func load() -> CLIProxyConfiguration {
        file.read(CLIProxyConfiguration.self) ?? CLIProxyConfiguration()
    }

    func save(_ configuration: CLIProxyConfiguration) throws(PreservedJSONFileError) {
        try file.write(configuration)
    }
}
