import SwiftUI

/// A setting the search led to, to be scrolled to and lit once. Asked for again, it is another arrival.
nonisolated struct SettingsArrival: Equatable, Sendable {

    let item : SettingsItem
    let count: Int
}

extension EnvironmentValues {

    @Entry var settingsArrival: SettingsArrival?
}
