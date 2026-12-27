#if os(macOS)
import AppKit

/// What is said before the app goes with something in it that could not be written to its file.
nonisolated enum UnsavedFilesWarning {

    case quit
    /// There is no hurry for an update: it waits until the files are seen to.
    case restart

    func title(for files: [String]) -> String {
        files.count == 1 ? "“\(files[0])” is not saved" : "\(files.count) files are not saved"
    }

    func message(for files: [String]) -> String {
        let them   = files.count == 1 ? "it" : "them"
        let names  = files.count == 1 ? "" : files.formatted(.list(type: .and)) + ". "
        let reason = "\(names)What you wrote in \(them) could not be put on disk."
        return switch self {
        case .quit:    "\(reason) Quitting now loses it."
        case .restart: "\(reason) See to \(them) first, then restart for the update."
        }
    }

    /// Going on is never what Return does.
    @MainActor
    func alert(for files: [String]) -> NSAlert {
        let alert = NSAlert()
        alert.alertStyle      = .warning
        alert.messageText     = title(for: files)
        alert.informativeText = message(for: files)
        switch self {
        case .quit:
            alert.addButton(withTitle: "Cancel")
            alert.addButton(withTitle: "Quit Anyway").hasDestructiveAction = true
        case .restart:
            alert.addButton(withTitle: "OK")
        }
        return alert
    }

    /// Whether to go on without them. `ask` shows the alert, and says whether its second button was pressed.
    @MainActor
    func isAccepted(
        _ files: [String],
        ask    : @MainActor (NSAlert) -> Bool = { $0.runModal() == .alertSecondButtonReturn }
    ) -> Bool {
        files.isEmpty || ask(alert(for: files))
    }
}
#endif
