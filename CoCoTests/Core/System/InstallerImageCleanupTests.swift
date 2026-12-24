#if os(macOS)
import Foundation
import Testing
@testable import CoCo

@Suite("Installer image cleanup")
struct InstallerImageCleanupTests {

    @Test("Only apps inside Applications are treated as installed")
    func installedLocationCheck() {
        let home = URL(fileURLWithPath: "/Users/tester")
        #expect(InstallerImageCleanup.isInstalledApp(URL(fileURLWithPath: "/Applications/CoCo.app"), homeDirectory: home))
        #expect(InstallerImageCleanup.isInstalledApp(URL(fileURLWithPath: "/Users/tester/Applications/CoCo.app"), homeDirectory: home))
        #expect(!InstallerImageCleanup.isInstalledApp(URL(fileURLWithPath: "/Volumes/CoCo/CoCo.app"), homeDirectory: home))
        #expect(!InstallerImageCleanup.isInstalledApp(URL(fileURLWithPath: "/Users/tester/Library/Developer/Xcode/DerivedData/CoCo.app"), homeDirectory: home))
    }

    @Test("Parses mounted .dmg images from hdiutil plist and ignores other volumes")
    func parsesDMGs() throws {
        let plist: [String: Any] = [
            "images": [
                [
                    "image-path": "/Users/tester/Downloads/CoCo-0.1.0-arm64.dmg",
                    "system-entities": [
                        ["mount-point": "/Volumes/CoCo"],
                    ],
                ],
                [
                    "image-path": "/Users/tester/Downloads/Backup.sparsebundle",
                    "system-entities": [
                        ["mount-point": "/Volumes/Backup"],
                    ],
                ],
                [
                    "image-path": "/Users/tester/Downloads/Other.dmg",
                    "system-entities": [
                        ["mount-point": "/private/tmp/other"],
                    ],
                ],
            ],
        ]
        let data   = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        let parsed = InstallerImageCleanup.parseMountedDMGs(from: data)

        #expect(parsed == [
            InstallerImageCleanup.MountedImage(
                imageURL : URL(fileURLWithPath: "/Users/tester/Downloads/CoCo-0.1.0-arm64.dmg"),
                volumeURL: URL(fileURLWithPath: "/Volumes/CoCo")
            ),
        ])
    }

    @Test("Matches only an existing .dmg whose CoCo.app has the same bundle identifier")
    func matchesBundleIDOnly() {
        let other = InstallerImageCleanup.MountedImage(
            imageURL : URL(fileURLWithPath: "/Users/tester/Downloads/Other.dmg"),
            volumeURL: URL(fileURLWithPath: "/Volumes/Other")
        )
        let missing = InstallerImageCleanup.MountedImage(
            imageURL : URL(fileURLWithPath: "/Users/tester/Downloads/Missing.dmg"),
            volumeURL: URL(fileURLWithPath: "/Volumes/Missing")
        )
        let real = InstallerImageCleanup.MountedImage(
            imageURL : URL(fileURLWithPath: "/Users/tester/Downloads/CoCo.dmg"),
            volumeURL: URL(fileURLWithPath: "/Volumes/CoCo")
        )

        let matched = InstallerImageCleanup.matchingInstaller(
            in: [other, missing, real],
            bundleID: "com.example.CoCo",
            bundleIDAt: { url in
                url.path.hasPrefix("/Volumes/CoCo/") ? "com.example.CoCo"
                    : url.path.hasPrefix("/Volumes/Missing/") ? "com.example.CoCo"
                    : "com.example.Other"
            },
            fileExists: { $0 != missing.imageURL.path }
        )

        #expect(matched == real)
    }
}
#endif
