#if os(macOS)
import AppIntents

// The words are written out: they are read from the source as the app is built.
nonisolated extension WorkspaceMode: AppEnum {

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Workspace Mode"

    static let caseDisplayRepresentations: [WorkspaceMode: DisplayRepresentation] = [
        .chat : "Chat",
        .files: "Files",
    ]
}
#endif
