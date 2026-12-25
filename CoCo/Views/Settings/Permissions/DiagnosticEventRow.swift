#if os(macOS)
import SwiftUI

/// One thing a connection did, in plain words, and the protocol's own under it once open.
struct DiagnosticEventRow: View {

    let event : ProviderDiagnosticEvent
    let isOpen: Bool
    let onOpen: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button(action: onOpen) {
                DiagnosticColumns(
                    agent   : event.provider.title,
                    event   : event.title,
                    result  : event.outcomeTitle,
                    duration: event.durationTitle,
                    isOpen  : isOpen
                )
                .font(.system(size: 12).monospacedDigit())
                .frame(height: 28)
                .contentShape(Rectangle())
            }
            .buttonStyle(SteadyButtonStyle())
            .accessibilityElement(children: .combine)
            .accessibilityValue(isOpen ? "Expanded" : "Collapsed")

            if isOpen {
                VStack(alignment: .leading, spacing: 4) {
                    fact("Method", event.kind)
                    fact("Phase", "\(event.phase.rawValue), \(event.direction.rawValue)")
                    fact("Outcome", event.outcome)
                    if event.withheldContent {
                        fact("Content", "Withheld from the log")
                    }
                }
                .padding(.horizontal, SettingsRowMetrics.inset)
                .padding(.top, 2)
                .padding(.bottom, 10)
                .transition(.opacity)
            }
        }
    }

    private func fact(
        _ title: String,
        _ value: String
    ) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(title)
                .foregroundStyle(SettingsInk.quiet)
                .frame(width: DiagnosticColumns.agentWidth, alignment: .leading)
            Text(value)
                .fontDesign(.monospaced)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
        }
        .font(.system(size: 11.5))
        .accessibilityElement(children: .combine)
    }
}
#endif
