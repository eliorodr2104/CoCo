#if os(macOS)
import SwiftUI

/// The whole license of a package, to read and copy.
struct ThirdPartyLicenseSheet: View {

    let package: ThirdPartyLicense

    /// Empty until it is read.
    @State
    private var text = ""

    @Environment(\.dismiss)
    private var dismiss

    @Environment(\.cocoTheme)
    private var theme

    var body: some View {
        let shape = CoCoRadii.shape(CoCoRadii.codeBox)

        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 3) {
                Text(package.rawValue)
                    .font(.system(size: 15, weight: .semibold))
                    .accessibilityAddTraits(.isHeader)
                Text(package.license)
                    .font(.system(size: 11.5))
                    .foregroundStyle(SettingsInk.quiet)
            }

            ScrollView {
                Text(text)
                    .font(.system(size: 11, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
            }
            .frame(height: 404)
            .background(Color(theme.surfaceColorName), in: shape)
            .clipShape(shape)
            .overlay {
                shape
                    .strokeBorder(Color.primary.opacity(SettingsInk.hairline))
                    .allowsHitTesting(false)
            }

            HStack {
                Spacer()
                Button("Done") { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }
        }
        .padding(20)
        .frame(width: 640)
        .background(Color(theme.groundColorName))
        .buttonStyle(.settings)
        .task {
            text = await package.text() ?? "This copy of CoCo came without the license text. Read it on GitHub."
        }
    }
}

#Preview("License · Dark") {
    ThirdPartyLicenseSheet(package: .sparkle)
        .preferredColorScheme(.dark)
}
#endif
