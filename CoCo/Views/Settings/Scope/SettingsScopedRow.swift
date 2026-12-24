#if os(macOS)
import SwiftUI

/// A row for something a project can have its own value of. It shows and changes the chosen project's, or this Mac's
/// when none is.
struct SettingsScopedRow<Control: View>: View {

    let item      : SettingsItem
    var detail    : String?
    let preference: OverridablePreference
    let services  : AppServices
    /// The value in words.
    var name      : (Bool) -> String = { $0 ? "On" : "Off" }

    @ViewBuilder
    let control: (Binding<Bool>) -> Control

    @Environment(\.settingsProject)
    private var project

    var body: some View {
        let setting = services.resolved(preference, in: project?.id)

        SettingsRow(title: item.title, detail: detail, item: item, isScoped: true) {
            if let project {
                SettingsScopeNote(
                    title       : item.title,
                    isOverridden: setting.isOverridden,
                    inherited   : name(setting.inheritedValue)
                ) {
                    services.reset(preference, in: project.id)
                }
            } else if let others {
                Text(others)
                    .font(.system(size: 11.5))
                    .foregroundStyle(SettingsInk.quiet)
            }
        } control: {
            control(Binding(
                get: { services.resolved(preference, in: project?.id).value },
                set: { services.set($0, for: preference, in: project?.id) }
            ))
        }
    }

    /// Who does not follow this Mac's value.
    private var others: String? {
        let names = services.projects(overriding: preference).map(\.name)
        return switch names.count {
        case 0:     nil
        case 1...2: "Overridden in \(names.joined(separator: " and "))"
        default:    "Overridden in \(names.count) projects"
        }
    }
}

extension SettingsScopedRow where Control == Toggle<Text> {

    init(
        _ item    : SettingsItem,
        detail    : String? = nil,
        preference: OverridablePreference,
        services  : AppServices
    ) {
        self.init(item: item, detail: detail, preference: preference, services: services) {
            Toggle(item.title, isOn: $0)
        }
    }
}
#endif
