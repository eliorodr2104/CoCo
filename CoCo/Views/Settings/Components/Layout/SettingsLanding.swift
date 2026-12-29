import SwiftUI

/// Puts a rim for a moment on what the search led to.
struct SettingsLanding: ViewModifier {

    let item        : SettingsItem
    let cornerRadius: CGFloat

    @State
    private var isMarked = false

    @Environment(\.settingsArrival)
    private var arrival

    func body(content: Content) -> some View {
        content
            .overlay {
                CoCoRadii.shape(cornerRadius)
                    .strokeBorder(.tint, lineWidth: 1.5)
                    .opacity(isMarked ? 1 : 0)
                    .animation(.easeOut(duration: 0.25), value: isMarked)
                    .allowsHitTesting(false)
            }
            .id(item)
            .task(id: arrival) {
                isMarked = arrival?.item == item
                guard isMarked else { return }

                try? await Task.sleep(for: .seconds(2))
                if !Task.isCancelled { isMarked = false }
            }
    }
}

extension View {

    /// Makes it a place the search can lead to; nil for one it does not know.
    @ViewBuilder
    func settingsLanding(
        _ item      : SettingsItem?,
        cornerRadius: CGFloat
    ) -> some View {
        if let item {
            modifier(SettingsLanding(item: item, cornerRadius: cornerRadius))
        } else {
            self
        }
    }
}
