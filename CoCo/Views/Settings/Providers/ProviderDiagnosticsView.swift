#if os(macOS)
import AppKit
import SwiftUI

/// Section showing redacted connection diagnostics: approved protocol metadata only (`COCO-004`).
struct ProviderDiagnosticsView: View {

    let services: AppServices

    @State
    private var events: [ProviderDiagnosticEvent] = []

    @State
    private var openEvent: ProviderDiagnosticEvent.ID?

    @State
    private var copiedNotice = false

    @Environment(\.accessibilityReduceMotion)
    private var reducesMotion

    var body: some View {
        SettingsSection(
            title : "\(SettingsItem.diagnostics.title) (\(events.count))",
            footer: "Connection metadata only, kept in memory for up to an hour.",
            item  : .diagnostics
        ) {
            HStack(spacing: 8) {
                Button("Refresh") {
                    Task { await reload() }
                }
                Button("Clear") {
                    Task {
                        await services.diagnostics.clear()
                        await reload()
                    }
                }
                .disabled(events.isEmpty)
                Button(copiedNotice ? "Copied" : "Copy Report") {
                    Task { await copyReport() }
                }
                .accessibilityLabel(copiedNotice ? "Copied" : "Copy Sanitized Report")
            }
        } content: {
            if events.isEmpty {
                Text("No connection events yet.")
                    .font(.system(size: 13))
                    .foregroundStyle(SettingsInk.quiet)
                    .settingsBlock()
            } else {
                DiagnosticColumns(agent: "Agent", event: "Event", result: "Result", duration: "Time")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(SettingsInk.quiet)
                    .padding(.vertical, 8)
                    .accessibilityHidden(true)

                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(events) { event in
                            DiagnosticEventRow(event: event, isOpen: openEvent == event.id) {
                                openEvent = openEvent == event.id ? nil : event.id
                            }
                        }
                    }
                    .padding(.vertical, 4)
                }
                .animation(reducesMotion ? nil : .smooth(duration: 0.25), value: openEvent)
                .frame(maxHeight: 220)
                .fixedSize(horizontal: false, vertical: events.count < 8)
            }
        }
        .task { await reload() }
    }

    private func reload() async {
        events = await services.diagnostics.snapshot()
    }

    private func copyReport() async {
        let report = await services.diagnostics.sanitizedReport()
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(report, forType: .string)
        copiedNotice = true
        try? await Task.sleep(for: .seconds(1.5))
        copiedNotice = false
    }
}

#Preview("Diagnostics · Dark") {
    SettingsPane {
        ProviderDiagnosticsView(services: .makePreviewServices())
    }
    .frame(width: 580, height: 260)
    .preferredColorScheme(.dark)
}
#endif
