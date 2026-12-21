import Foundation

/// Persists global and per-project MCP server definitions atomically as JSON (`COCO-005`).
actor MCPServerStore {

    struct Snapshot: Sendable, Codable, Equatable {
        var global          : [MCPServerConfig]
        var projectOverrides: [String: [MCPServerConfig]]

        init(
            global          : [MCPServerConfig] = [],
            projectOverrides: [UUID: [MCPServerConfig]] = [:]
        ) {
            self.global           = global
            self.projectOverrides = Dictionary(
                uniqueKeysWithValues: projectOverrides.map { ($0.key.uuidString, $0.value) }
            )
        }

        var typedOverrides: [UUID: [MCPServerConfig]] {
            var mapped: [UUID: [MCPServerConfig]] = [:]
            for (key, value) in projectOverrides {
                if let uuid = UUID(uuidString: key) {
                    mapped[uuid] = value
                }
            }
            return mapped
        }
    }

    private let fileURL: URL?
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    init(fileURL: URL? = CoCoAppSupport.fileURL(named: "mcp-servers.json")) {
        self.fileURL = fileURL
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    }

    func load() -> (global: [MCPServerConfig], project: [UUID: [MCPServerConfig]]) {
        guard let fileURL,
              let data = try? Data(contentsOf: fileURL),
              let snapshot = try? decoder.decode(Snapshot.self, from: data) else {
            return ([], [:])
        }
        return (snapshot.global, snapshot.typedOverrides)
    }

    func save(
        global : [MCPServerConfig],
        project: [UUID: [MCPServerConfig]]
    ) throws {
        guard let fileURL else { return }

        try CoCoAppSupport.ensureParentDirectory(for: fileURL)
        let snapshot = Snapshot(
            global          : global,
            projectOverrides: project
        )
        let data = try encoder.encode(snapshot)
        try data.write(to: fileURL, options: .atomic)
    }
}
