#if os(macOS)
import SwiftUI

/// An icon and two lines in the middle of the inspector, where there is nothing else to show.
struct InspectorNote: View {

    let symbol : String
    let title  : String
    let message: String
    /// What there is to do about it.
    var action : (title: String, perform: () -> Void)?

    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: symbol)
                .font(.system(size: 22, weight: .light))
                .foregroundStyle(.tertiary)
                .padding(.bottom, 4)
            Text(title)
                .font(.system(size: 13, weight: .medium))
            Text(message)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
            if let action {
                Button(action.title, action: action.perform)
                    .controlSize(.regular)
                    .padding(.top, 8)
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: 240)
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: action == nil ? .combine : .contain)
    }
}
#endif
