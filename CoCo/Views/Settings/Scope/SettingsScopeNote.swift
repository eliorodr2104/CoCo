#if os(macOS)
import SwiftUI

/// Whose value a control has, said by VoiceOver alone. Nothing on the row shows it.
struct SettingsScopeNote: ViewModifier {

    let isOverridden: Bool
    /// What the project has when it has nothing of its own.
    let inherited   : String

    @Environment(\.settingsProject)
    private var project

    func body(content: Content) -> some View {
        content.accessibilityHint(Self.words(for: project?.name, isOverridden: isOverridden, inherited: inherited))
    }

    /// Empty for this Mac's own value, which follows no other.
    static func words(
        for project : String?,
        isOverridden: Bool,
        inherited   : String
    ) -> String {
        guard let project else { return "" }

        return isOverridden ? "Set for \(project). This Mac: \(inherited)." : "Follows this Mac."
    }
}

extension View {

    func settingsScopeHint(
        isOverridden: Bool,
        inherited   : String
    ) -> some View {
        modifier(SettingsScopeNote(isOverridden: isOverridden, inherited: inherited))
    }
}
#endif
