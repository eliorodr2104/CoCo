#if os(macOS)
import AppKit
import Foundation

/// Detects a still-mounted CoCo `.dmg` installer on launch from Applications and offers to eject it
/// and move the disk image file to the Trash.
///
/// Runs off the main actor and verifies the mounted bundle identifier matches the running app so it
/// never touches unrelated disk images or fires during development/test runs.
nonisolated struct InstallerImageCleanup: Sendable {

    struct MountedImage: Sendable, Equatable {
        let imageURL : URL
        let volumeURL: URL
    }

    static func checkAndOfferCleanup(
        appURL  : URL = Bundle.main.bundleURL,
        bundleID: String? = Bundle.main.bundleIdentifier
    ) {
        guard let bundleID, !bundleID.isEmpty, isInstalledApp(appURL) else { return }

        Task.detached(priority: .utility) {
            guard let image = findMatchingInstaller(bundleID: bundleID) else { return }

            await MainActor.run {
                offerCleanup(for: image)
            }
        }
    }

    /// True only when running from `/Applications` or `~/Applications`, never from Xcode/DerivedData or a DMG.
    static func isInstalledApp(_ appURL: URL, homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser) -> Bool {
        let path   = appURL.standardizedFileURL.path
        let system = "/Applications/"
        let user   = homeDirectory.appending(path: "Applications").standardizedFileURL.path + "/"
        return path.hasPrefix(system) || path.hasPrefix(user)
    }

    /// Parses `hdiutil info -plist` output into mounted `.dmg` image/volume pairs.
    static func parseMountedDMGs(from plistData: Data) -> [MountedImage] {
        guard let root = try? PropertyListSerialization.propertyList(from: plistData, format: nil) as? [String: Any],
              let images = root["images"] as? [[String: Any]] else { return [] }

        var results: [MountedImage] = []
        for entry in images {
            guard let rawImagePath = entry["image-path"] as? String else { continue }
            let imageURL = URL(fileURLWithPath: rawImagePath).standardizedFileURL
            guard imageURL.pathExtension.lowercased() == "dmg" else { continue }

            let entities = entry["system-entities"] as? [[String: Any]] ?? []
            for entity in entities {
                guard let mountPoint = entity["mount-point"] as? String,
                      mountPoint.hasPrefix("/Volumes/") else { continue }
                results.append(MountedImage(
                    imageURL : imageURL,
                    volumeURL: URL(fileURLWithPath: mountPoint).standardizedFileURL
                ))
            }
        }
        return results
    }

    /// Picks the first mounted `.dmg` containing a `.app` bundle with `bundleID`.
    static func matchingInstaller(
        in candidates: [MountedImage],
        bundleID     : String,
        bundleIDAt   : (URL) -> String? = { Bundle(url: $0)?.bundleIdentifier },
        fileExists   : (String) -> Bool = { FileManager.default.fileExists(atPath: $0) }
    ) -> MountedImage? {
        candidates.first { candidate in
            guard fileExists(candidate.imageURL.path) else { return false }
            let appURL = candidate.volumeURL.appending(path: "CoCo.app")
            return bundleIDAt(appURL) == bundleID
        }
    }

    private static func findMatchingInstaller(bundleID: String) -> MountedImage? {
        guard let data = readHDIUtilPlist() else { return nil }
        let candidates = parseMountedDMGs(from: data)
        return matchingInstaller(in: candidates, bundleID: bundleID)
    }

    private static func readHDIUtilPlist() -> Data? {
        let process = Process()
        let pipe    = Pipe()
        process.executableURL  = URL(fileURLWithPath: "/usr/bin/hdiutil")
        process.arguments      = ["info", "-plist"]
        process.standardOutput = pipe
        process.standardError  = FileHandle.nullDevice
        do {
            try process.run()
        } catch {
            return nil
        }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0, !data.isEmpty else { return nil }
        return data
    }

    @MainActor
    private static func offerCleanup(for image: MountedImage) {
        let alert = NSAlert()
        alert.alertStyle      = .informational
        alert.messageText     = "Eject the CoCo installer?"
        alert.informativeText = "CoCo is installed in Applications. You can eject “\(image.volumeURL.lastPathComponent)” and move \(image.imageURL.lastPathComponent) to the Trash."
        alert.addButton(withTitle: "Eject & Move to Trash")
        alert.addButton(withTitle: "Keep")

        guard alert.runModal() == .alertFirstButtonReturn else { return }

        Task.detached(priority: .userInitiated) {
            do {
                try await NSWorkspace.shared.unmountAndEjectDevice(at: image.volumeURL)
                try FileManager.default.trashItem(at: image.imageURL, resultingItemURL: nil)
            } catch {
                // Leave the image untouched if Finder or permissions refuse ejection/trashing.
            }
        }
    }
}
#endif
