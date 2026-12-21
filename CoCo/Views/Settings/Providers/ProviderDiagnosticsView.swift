#if os(macOS)
import AppKit
import SwiftUI

/// Form section showing redacted connection diagnostics: approved protocol metadata only (`COCO-004`).
struct ProviderDiagnosticsView: View {

    let services: AppServices

    @State
    private var events: [ACPDiagnosticEvent] = []

    @State
    private var copiedNotice = false

    var body: some View {
        Section {
            if events.isEmpty {
                Text("No connection events recorded yet.")
                    .foregroundStyle(.secondary)
            } else {
                Table(events) {
                    TableColumn("Provider") { event in
                        Text(event.provider.title)
                    }
                    TableColumn("Phase") { event in
                        Text(event.phase.rawValue)
                    }
                    TableColumn("Kind") { event in
                        Text(event.kind)
                            .font(.system(.caption, design: .monospaced))
                    }
                    TableColumn("Outcome") { event in
                        Text(event.withheldContent ? "\(event.outcome) [withheld]" : event.outcome)
                    }
                    TableColumn("Duration") { event in
                        Text(event.durationMs.map { String(format: "%.0f ms", $0) } ?? "—")
                            .monospacedDigit()
                    }
                }
                .frame(height: 220)
            }

            HStack {
                Button(copiedNotice ? "Copied" : "Copy Sanitized Report") {
                    Task { await copyReport() }
                }
                Spacer()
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
            }
            .controlSize(.small)
        } header: {
            Text("Redacted Diagnostics (\(events.count))")
                .task { await reload() }
        }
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
    Form {
        ProviderDiagnosticsView(services: .makePreviewServices())
    }
    .formStyle(.grouped)
    .frame(width: 580, height: 260)
    .preferredColorScheme(.dark)
}
#endif
