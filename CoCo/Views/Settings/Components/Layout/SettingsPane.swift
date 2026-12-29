#if os(macOS)
import SwiftUI

/// The column of a pane. It scrolls to what the search led to.
struct SettingsPane<Content: View>: View {

    @ViewBuilder
    let content: Content

    /// What it has just scrolled to. Rows that are read from disk can still push it away.
    @State
    private var landing: SettingsItem?

    @Environment(\.settingsArrival)
    private var arrival

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: SettingsRowMetrics.sectionGap) {
                    content
                }
                .frame(maxWidth: SettingsRowMetrics.paneWidth)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, SettingsRowMetrics.paneMargin)
                .padding(.bottom, 32)
            }
            .contentMargins(.top, 16, for: .scrollContent)
            .scrollBounceBehavior(.basedOnSize)
            .scrollEdgeEffectStyle(.soft, for: .top)
            .task(id: arrival) {
                guard let arrival else { return }

                // Its row is there once the pane is.
                try? await Task.sleep(for: .milliseconds(60))
                guard !Task.isCancelled else { return }

                landing = arrival.item
                show(arrival.item, in: proxy)
                try? await Task.sleep(for: .seconds(1))
                if !Task.isCancelled { landing = nil }
            }
            .onScrollGeometryChange(for: CGFloat.self, of: \.contentSize.height) { _, _ in
                if let landing { show(landing, in: proxy) }
            }
        }
        .foregroundStyle(.primary)
        .toggleStyle(.settings)
        .buttonStyle(.settings)
    }

    private func show(
        _ item  : SettingsItem,
        in proxy: ScrollViewProxy
    ) {
        withAnimation(reducesMotion ? nil : .smooth(duration: 0.4)) {
            proxy.scrollTo(item, anchor: .center)
        }
    }
}
#endif
