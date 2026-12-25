#if os(macOS)
import CryptoKit
import Foundation
import Testing

/// `scripts/build-appcast.sh` with a key made for the test, and a stand-in for Sparkle's `sign_update` that signs with it.
@Suite("The appcast")
nonisolated struct AppcastScriptTests {

    private struct Run {
        let status: Int32
        let output: String
        let feed  : XMLDocument?
    }

    private func run(key: Curve25519.Signing.PrivateKey, isPair: Bool = true, secret: String = "secret") throws -> Run {
        let files  = FileManager.default
        let folder = files.temporaryDirectory.appending(path: "CoCo-Appcast-\(UUID().uuidString)")
        defer { try? files.removeItem(at: folder) }
        let contents = folder.appending(path: "CoCo.app/Contents")
        try files.createDirectory(at: contents, withIntermediateDirectories: true)

        let known = isPair ? key.publicKey : Curve25519.Signing.PrivateKey().publicKey
        let info  = [
            "CFBundleShortVersionString": "0.0.3", "CFBundleVersion": "3", "LSMinimumSystemVersion": "26.6",
            "SUPublicEDKey": known.rawRepresentation.base64EncodedString(),
        ]
        try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
            .write(to: contents.appending(path: "Info.plist"))
        let image = Data((0..<4096).map { UInt8($0 % 251) })
        try image.write(to: folder.appending(path: "CoCo.dmg"))
        try Data("Live Plan: a <b> & more\n/ Commands\n".utf8).write(to: folder.appending(path: "notes.txt"))
        let signer    = folder.appending(path: "sign_update")
        let signature = try key.signature(for: image).base64EncodedString()
        try Data("#!/bin/sh\ncat >/dev/null\necho '\(signature)'\n".utf8).write(to: signer)
        try files.setAttributes([.posixPermissions: 0o755], ofItemAtPath: signer.path)

        let root    = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let process = Process()
        let pipe    = Pipe()
        process.executableURL = URL(filePath: "/bin/bash")
        process.arguments     = [
            root.appending(path: "scripts/build-appcast.sh").path,
            folder.appending(path: "CoCo.app").path, folder.appending(path: "CoCo.dmg").path,
            "https://example.com/v0.0.3/CoCo.dmg?a=1&b=2", folder.appending(path: "appcast.xml").path,
            folder.appending(path: "notes.txt").path,
        ]
        process.environment = ProcessInfo.processInfo.environment
            .filter { ["PATH", "HOME", "TMPDIR", "DEVELOPER_DIR", "CFFIXED_USER_HOME"].contains($0.key) }
            .merging(["SPARKLE_EDDSA_KEY": secret, "SIGN_UPDATE": signer.path]) { $1 }
        process.standardOutput = pipe
        process.standardError  = pipe
        try process.run()
        let output = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return Run(
            status: process.terminationStatus,
            output: String(decoding: output, as: UTF8.self),
            feed  : try? XMLDocument(contentsOf: folder.appending(path: "appcast.xml"))
        )
    }

    @Test("It offers the app's version and build, with its notes and a signature that holds")
    func feed() throws {
        let key  = Curve25519.Signing.PrivateKey()
        let run  = try run(key: key)
        #expect(run.status == 0, "\(run.output)")
        let item = try #require(try run.feed?.nodes(forXPath: "//item").first as? XMLElement)
        func text(_ name: String) -> String? { item.elements(forName: name).first?.stringValue }
        #expect(text("sparkle:version") == "3")
        #expect(text("sparkle:shortVersionString") == "0.0.3")
        #expect(text("sparkle:minimumSystemVersion") == "26.6")
        #expect(text("description")?.contains("Live Plan: a <b> & more\n/ Commands") == true)

        let enclosure = try #require(item.elements(forName: "enclosure").first)
        #expect(enclosure.attribute(forName: "url")?.stringValue == "https://example.com/v0.0.3/CoCo.dmg?a=1&b=2")
        #expect(enclosure.attribute(forName: "length")?.stringValue == "4096")
        #expect(enclosure.attribute(forName: "sparkle:edSignature")?.stringValue?.count == 88)
    }

    @Test("No secret, or one that is not the pair of the app's key, makes no feed")
    func refusal() throws {
        let other = try run(key: Curve25519.Signing.PrivateKey(), isPair: false)
        #expect(other.status != 0)
        #expect(other.output.contains("not the pair"))
        #expect(other.feed == nil)

        let none = try run(key: Curve25519.Signing.PrivateKey(), secret: "")
        #expect(none.status != 0)
        #expect(none.output.contains("SPARKLE_EDDSA_KEY is not set"))
        #expect(none.feed == nil)
    }
}
#endif
