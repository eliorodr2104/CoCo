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

    private var file: PreservedJSONFile

    init(fileURL: URL? = CoCoAppSupport.fileURL(named: "mcp-servers.json")) {
        self.file = PreservedJSONFile(url: fileURL)
    }

    func load() -> (global: [MCPServerConfig], project: [UUID: [MCPServerConfig]]) {
        guard let snapshot = file.read(Snapshot.self) else { return ([], [:]) }

        return (snapshot.global, snapshot.typedOverrides)
    }

    func save(
        global : [MCPServerConfig],
        project: [UUID: [MCPServerConfig]]
    ) throws(PreservedJSONFileError) {
        try file.write(
            Snapshot(
                global          : global,
                projectOverrides: project
            )
        )
    }
}
