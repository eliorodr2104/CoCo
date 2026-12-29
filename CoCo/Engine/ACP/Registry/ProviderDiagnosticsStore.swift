import Foundation

/// Bounded in-memory ring buffer storing redacted ACP/CLI connection diagnostics (`COCO-004`).
actor ProviderDiagnosticsStore {

    private let maxEvents: Int
    private let maxAge   : TimeInterval
    private var events   : [ProviderDiagnosticEvent] = []

    init(
        maxEvents: Int = 200,
        maxAge   : TimeInterval = 3600
    ) {
        self.maxEvents = max(1, maxEvents)
        self.maxAge    = max(1, maxAge)
    }

    func record(_ event: ProviderDiagnosticEvent) {
        events.append(event)
        prune(now: event.timestamp)
    }

    func snapshot(for provider: ModelProvider? = nil) -> [ProviderDiagnosticEvent] {
        prune(now: Date())
        if let provider {
            return events.filter { $0.provider == provider }
        }
        return events
    }

    func clear(for provider: ModelProvider? = nil) {
        if let provider {
            events.removeAll { $0.provider == provider }
        } else {
            events.removeAll()
        }
    }

    /// Exports a redacted plain-text report safe to copy into bug reports without leaking secrets.
    func sanitizedReport(for provider: ModelProvider? = nil) -> String {
        let rows = snapshot(for: provider)
        guard !rows.isEmpty else {
            return "No diagnostic events recorded."
        }
        let formatter = ISO8601DateFormatter()
        var lines = ["CoCo Sanitized Diagnostics Report (\(rows.count) events)"]
        for row in rows {
            let ms = row.durationMs.map { String(format: "%.0fms", $0) } ?? "-"
            let cid = row.correlationID ?? "-"
            let redacted = row.withheldContent ? " [content withheld]" : ""
            lines.append(
                "\(formatter.string(from: row.timestamp)) | \(row.provider.rawValue) | \(row.phase.rawValue) | \(row.direction.rawValue) | \(row.kind) | id=\(cid) | \(ms) | \(row.outcome)\(redacted)"
            )
        }
        return lines.joined(separator: "\n")
    }

    private func prune(now: Date) {
        let cutoff = now.addingTimeInterval(-maxAge)
        events.removeAll { $0.timestamp < cutoff }
        if events.count > maxEvents {
            events.removeFirst(events.count - maxEvents)
        }
    }
}
