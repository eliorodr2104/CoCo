#if os(macOS)
import Foundation

/// How an agent is started, as it is typed. It is nobody's until it is saved.
nonisolated struct ProviderLaunchDraft: Sendable, Equatable {

    var executable: String
    /// One to a line.
    var arguments : String

    init(_ profile: ProviderProfile) {
        executable = profile.executable
        arguments  = profile.arguments.joined(separator: "\n")
    }

    var hasExecutable: Bool {
        !executable.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// Against what was typed, not what comes of it: opening the fields and closing them changes nothing.
    func isChanged(from profile: ProviderProfile) -> Bool {
        self != ProviderLaunchDraft(profile)
    }

    /// `profile` with what is in the fields.
    func applied(to profile: ProviderProfile) -> ProviderProfile {
        var profile = profile
        profile.executable = executable
        profile.arguments  = arguments
            .split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        return profile
    }
}
#endif
