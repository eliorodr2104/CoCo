import Foundation

/// What went wrong in a tool's step, read from what it printed.
nonisolated struct ToolFailure: Sendable, Hashable {

    let exitCode: Int?
    /// The line that says what is wrong, when one does.
    let reason  : String?

    init(
        exitCode: Int?,
        output  : String?
    ) {
        self.exitCode = exitCode
        let lines = (output ?? "").split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        let line  = lines.first { $0.firstMatch(of: /(?i)\b(?:error|fatal)\b/) != nil } ?? lines.first(where: Self.isError)
        reason = line.map { $0.count > 160 ? $0.prefix(159) + "…" : $0 }
    }

    /// The exit code, and the reason unless it is already in what is `shown` of the output.
    func headline(over shown: String?) -> String? {
        let isShown = reason.map { shown?.contains($0) == true } ?? true
        let parts   = [exitCode.map { "Exit code \($0)" }, isShown ? nil : reason].compactMap(\.self)
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    /// Whether a line of output is about something that went wrong.
    static func isError(_ line: String) -> Bool {
        line.firstMatch(of: /(?i)\b(?:error|fatal|failed|failure|denied|rejected|exception|panic(?:ked)?|cannot|could not|not found|no such file)\b/) != nil
            && line.firstMatch(of: /(?i)\b(?:0|no) (?:errors?|failures?|failed)\b/) == nil
    }

    /// What goes with a failure into the composer unless the person says something else. It asks for a look, and
    /// runs nothing.
    static let request = "Find the cause and fix it."
}
