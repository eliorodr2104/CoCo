#if os(macOS)
import Foundation

/// How a known editor is told to open a file on a line: the tool inside its own bundle and what to pass it.
///
/// The tool is run directly, never through a shell, so nothing in a path an agent wrote can be a command.
nonisolated struct EditorLineJump: Sendable, Equatable {

    let executable: URL
    let arguments : [String]

    /// Nil for an app that is not one of these editors, a file with no absolute path, or a line that cannot be.
    init?(
        file    : URL,
        line    : Int,
        app     : URL,
        bundleID: String?
    ) {
        // Absolute, so that a path never reads as an option.
        guard file.isFileURL, file.path.hasPrefix("/"), line > 0 else { return nil }

        let place = "\(file.path):\(line)"
        let tool: String
        switch bundleID {
        case "com.apple.dt.Xcode":
            tool      = "Contents/Developer/usr/bin/xed"
            arguments = ["--line", "\(line)", file.path]
        case "com.microsoft.VSCode":
            tool      = "Contents/Resources/app/bin/code"
            arguments = ["--goto", place]
        case "com.todesktop.230313mzl4w4u92":
            tool      = "Contents/Resources/app/bin/cursor"
            arguments = ["--goto", place]
        case "dev.zed.Zed":
            tool      = "Contents/MacOS/cli"
            arguments = [place]
        default:
            return nil
        }
        executable = app.appending(path: tool)
    }

    /// Starts the tool without waiting for it. False if it cannot start; `fallback` runs if it fails later.
    func run(orElse fallback: @escaping @MainActor () -> Void) -> Bool {
        let process = Process()
        process.executableURL  = executable
        process.arguments      = arguments
        process.standardInput  = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError  = FileHandle.nullDevice
        process.terminationHandler = { process in
            guard process.terminationStatus != 0 else { return }

            Task { @MainActor in fallback() }
        }
        do {
            try process.run()
            return true
        } catch {
            return false
        }
    }
}
#endif
