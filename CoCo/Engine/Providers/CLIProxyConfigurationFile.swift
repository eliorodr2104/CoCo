import Foundation

/// Persists the CLIProxyAPI configuration atomically as JSON only this account can read.
actor CLIProxyConfigurationFile {

    private var file: PreservedJSONFile

    init(fileURL: URL? = CoCoAppSupport.fileURL(named: "cli-proxy.json")) {
        self.file = PreservedJSONFile(url: fileURL)
    }

    func load() -> CLIProxyConfiguration {
        file.read(CLIProxyConfiguration.self) ?? CLIProxyConfiguration()
    }

    func save(_ configuration: CLIProxyConfiguration) throws(PreservedJSONFileError) {
        try file.write(configuration)
    }
}
