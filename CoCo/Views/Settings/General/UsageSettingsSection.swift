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

    /// What came of the last thing done, told under its name.
    @State
    private var historyResult: String?

    @State
    private var importResult: String?

    @State
    private var importedTurns = 0

    @State
    private var importing: Task<Void, Never>?

    /// The same history an empty chat can show; nil when there is too little of it.
    @State
    private var digest: UsageDigest?

    var body: some View {
        SettingsSection(
            title : "Usage",
            footer: "Daily counts only, kept on this Mac: no messages, titles, or paths."
        ) {
            if let digest {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .top, spacing: 28) {
                        UsageHeatmap(days: digest.days)
                        UsageSummary(digest: digest, axis: .vertical)
                    }
                    VStack(alignment: .leading, spacing: 14) {
                        UsageSummary(digest: digest, axis: .horizontal)
                        UsageHeatmap(days: digest.days)
                    }
                }
                .settingsBlock()
                .transition(.opacity)
            }

            SettingsRow(.usageHistory, detail: historyResult ?? "What CoCo counted itself.") {
                HStack(spacing: 8) {
                    Button("Export…", action: export)
                    Button("Clear…") {
                        request = .clear
                    }
                    .accessibilityLabel("Clear Usage History…")
                }
            }
            .confirmationDialog(
                "Clear usage history?",
                isPresented: isAsking(.clear)
            ) {
                Button("Clear Usage History", role: .destructive, action: clear)
            } message: {
                Text("Your conversations and imported turns stay. The counts can’t be recovered.")
            }

            SettingsRow(.importedSessions, detail: importDetail) {
                HStack(spacing: 8) {
                    if importing != nil {
                        SettingsProgress(text: "Reading…")
                        Button("Stop") {
                            importing?.cancel()
                        }
                    } else {
                        if importedTurns > 0 {
                            Button("Remove Imported", action: removeImported)
                        }
                        Button(importedTurns > 0 ? "Import Again…" : "Import…") {
                            request = .importing
                        }
                    }
                }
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
        .animation(.easeOut(duration: 0.2), value: digest != nil)
        .task {
            await count()
        }
    }

    private var importDetail: String {
        importResult ?? (importedTurns > 0 ? "\(importedTurns.formatted()) turns imported" : "Turns you had in those tools, outside CoCo.")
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
            await count()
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
            await count()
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
            await count()
        }
    }

    private func count() async {
        digest        = await services.usageHistoryDigest()
        importedTurns = await services.importedUsage.days().reduce(0) { $0 + $1.turns }
    }
}
#endif
