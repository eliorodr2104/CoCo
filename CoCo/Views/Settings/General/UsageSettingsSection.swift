#if os(macOS)
import SwiftUI
import UniformTypeIdentifiers

/// The usage history in Settings: what is kept, bringing in other apps' turns, saving a copy and
/// forgetting. What CoCo counted and what was imported are cleared apart.
struct UsageSettingsSection: View {

    private enum Request: String, Identifiable {

        case clear
        case importing

        var id: Self { self }
    }

    let services: AppServices

    @State
    private var request: Request?

    @State
    private var exported: UsageExportDocument?

    /// What came of the last thing done, told beside its button.
    @State
    private var historyResult: String?

    @State
    private var importResult: String?

    @State
    private var importedTurns = 0

    @State
    private var importing: Task<Void, Never>?

    var body: some View {
        Section {
            LabeledContent("Usage history") {
                HStack(spacing: 8) {
                    if let historyResult {
                        Text(historyResult)
                    }
                    Button("Export…", action: export)
                    Button("Clear Usage History…") {
                        request = .clear
                    }
                }
                .controlSize(.small)
            }
            .confirmationDialog(
                "Clear usage history?",
                isPresented: isAsking(.clear)
            ) {
                Button("Clear Usage History", role: .destructive, action: clear)
            } message: {
                Text("Your conversations and imported turns stay. The counts can’t be recovered.")
            }

            LabeledContent("Claude and Codex sessions") {
                HStack(spacing: 8) {
                    if importing != nil {
                        ProgressView()
                            .controlSize(.small)
                        Button("Stop") {
                            importing?.cancel()
                        }
                    } else {
                        if let importResult {
                            Text(importResult)
                        } else if importedTurns > 0 {
                            Text("\(importedTurns) turns imported")
                        }
                        if importedTurns > 0 {
                            Button("Remove Imported", action: removeImported)
                        }
                        Button(importedTurns > 0 ? "Import Again…" : "Import…") {
                            request = .importing
                        }
                    }
                }
                .controlSize(.small)
            }
            .confirmationDialog(
                "Import turns from Claude and Codex?",
                isPresented: isAsking(.importing)
            ) {
                Button("Import", action: runImport)
            } message: {
                Text("""
                CoCo reads the sessions these tools keep on this Mac and changes nothing in them. It keeps \
                only how many turns you had each day and with which model, for the last 26 weeks. Turns sent \
                from CoCo are left out.
                """)
            }
        } header: {
            Text("Usage")
        } footer: {
            Text("Daily counts of turns and tokens, kept only on this Mac. No messages, titles, or paths.")
        }
        .fileExporter(
            isPresented    : Binding(get: { exported != nil }, set: { if !$0 { exported = nil } }),
            document       : exported,
            contentType    : .json,
            defaultFilename: "CoCo Usage"
        ) { result in
            switch result {
                case .success:            historyResult = "Exported"
                case .failure(let error): historyResult = error.localizedDescription
            }
        }
        .task {
            await countImported()
        }
    }

    private func isAsking(_ asked: Request) -> Binding<Bool> {
        Binding(get: { request == asked }, set: { if !$0, request == asked { request = nil } })
    }

    private func export() {
        Task {
            do {
                exported = try await services.usageExport()
            } catch {
                historyResult = error.localizedDescription
            }
        }
    }

    private func clear() {
        Task {
            do {
                try await services.clearUsage()
                historyResult = "Cleared"
            } catch {
                historyResult = error.localizedDescription
            }
        }
    }

    private func runImport() {
        importResult = nil
        importing = Task {
            do {
                let turns = try await services.importUsage()
                importResult = turns == 0 ? "No turns found" : nil
            } catch {
                importResult = error.localizedDescription
            }
            await countImported()
            importing = nil
        }
    }

    private func removeImported() {
        Task {
            do {
                try await services.removeImportedUsage()
                importResult = "Removed"
            } catch {
                importResult = error.localizedDescription
            }
            await countImported()
        }
    }

    private func countImported() async {
        importedTurns = await services.importedUsage.days().reduce(0) { $0 + $1.turns }
    }
}
#endif
