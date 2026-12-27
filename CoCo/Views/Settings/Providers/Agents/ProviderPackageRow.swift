#if os(macOS)
import SwiftUI

/// The npm package an adapter comes in, to copy. Where it is installed, its tooltip tells.
struct ProviderPackageRow: View {

    let name: String
    let path: String?

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "shippingbox")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(SettingsInk.quiet)
                .frame(width: 16)
                .accessibilityHidden(true)
            Text("Package")
                .font(.system(size: 12))
                .foregroundStyle(SettingsInk.quiet)
                .fixedSize()
            Text(name)
                .font(.system(size: 12, weight: .medium, design: .monospaced))
                .lineLimit(1)
                .truncationMode(.middle)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .help([name, path].compactMap(\.self).joined(separator: "\n"))
            ProviderCopyButton(title: "Copy Package Name", text: name)
        }
        .padding(.leading, 14)
        .padding(.trailing, 8)
        .frame(height: 40)
        .providerWell()
        .accessibilityElement(children: .contain)
    }
}
#endif
