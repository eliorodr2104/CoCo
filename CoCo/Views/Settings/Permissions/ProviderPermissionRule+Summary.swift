#if os(macOS)
import Foundation

/// A saved rule as it is told in Settings.
nonisolated extension ProviderPermissionRule {

    /// What the agent asked to do.
    var actionTitle: String {
        let title = matchTitle.trimmingCharacters(in: CharacterSet(charactersIn: "`").union(.whitespacesAndNewlines))
        // An agent often names a command by the command alone.
        let isBareCommand = toolKind == .execute && targets.contains { $0.hasPrefix("$ \(title)") }
        return isBareCommand ? "Run \(title)" : title
    }

    var projectName: String {
        (projectPath as NSString).lastPathComponent
    }

    /// An older rule that allows names no target, and is no longer followed.
    var isFollowed: Bool {
        decision == .deny || !targets.isEmpty
    }

    var stateTitle: String {
        guard isFollowed else { return "Asks again" }

        return decision == .allow ? "Allowed" : "Denied"
    }

    /// What it covers, from the project's folder.
    var shortTarget: String {
        guard !targets.isEmpty else { return decision == .deny ? "Any target" : "Saved without a target" }

        return targets
            .filter { $0 != "in \(projectPath)" }
            .map { $0.hasPrefix("$ ") ? String($0.dropFirst(2)) : $0.replacingOccurrences(of: "\(projectPath)/", with: "") }
            .joined(separator: ", ")
    }

    /// All of it, in full.
    var fullText: String {
        ([matchTitle] + targets + ["\(provider.title), only in \(projectPath)"]).joined(separator: "\n")
    }
}
#endif
