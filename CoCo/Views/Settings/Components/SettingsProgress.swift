import SwiftUI

/// Something under way, said beside its button.
struct SettingsProgress: View {

    let text: String

    var body: some View {
        HStack(spacing: 6) {
            ProgressView()
                .controlSize(.small)
            Text(text)
                .font(.system(size: 12))
                .foregroundStyle(SettingsInk.quiet)
        }
        .accessibilityElement(children: .combine)
    }
}
