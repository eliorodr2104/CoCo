#if os(macOS)
import SwiftUI

/// Whether a provider can be used, as a dot. One that is not installed is not a fault.
struct ProviderStateDot: View {

    let availability: ProviderAvailability

    var body: some View {
        SettingsStatusDot(color: [.missing, .notConfigured].contains(availability) ? nil : availability.color)
    }
}
#endif
