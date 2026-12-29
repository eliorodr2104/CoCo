import Foundation
import Testing
@testable import CoCo

@Suite("Licenses of what comes inside the app")
struct ThirdPartyLicenseTests {

    /// These only help to build it: the first a command of SwiftTerm's, the other CodeEditTextView's own checks.
    private static let tools: Set = ["swift-argument-parser", "swiftlintplugin"]

    @Test("Each package comes with its license, and with where it is from", arguments: ThirdPartyLicense.allCases)
    func texts(package: ThirdPartyLicense) async throws {
        // Many of them have no title, only what they allow.
        let words = [
            "MIT License"         : "Permission is hereby granted, free of charge",
            "BSD 3-Clause License": "Redistribution and use in source and binary forms",
            "Apache License 2.0"  : "Apache License\n                           Version 2.0",
            "Unicode License"     : "copy of the Unicode data files and any associated documentation",
        ]
        let text = try #require(await package.text())
        #expect(text.contains(try #require(words[package.license])))
        #expect(package.repository != nil)
    }

    @Test("There is a license for each package the app is built with, and none for one it is not")
    func isComplete() throws {
        struct Resolved: Decodable {

            struct Pin: Decodable { let identity: String }

            let pins: [Pin]
        }
        let root = URL(filePath: #filePath).pathComponents.dropLast(5).joined(separator: "/")
        let file = URL(filePath: root + "/CoCo.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved")
        let used = try JSONDecoder().decode(Resolved.self, from: Data(contentsOf: file)).pins.map(\.identity)
        let told = ThirdPartyLicense.allCases.filter { $0 != .icu && $0 != .devicon }.compactMap { $0.repository?.lastPathComponent.lowercased() }
        #expect(Set(used) == Self.tools.union(told))

        let texts = Bundle.main.urls(forResourcesWithExtension: "txt", subdirectory: nil)?.map(\.lastPathComponent) ?? []
        #expect(Set(texts.filter { $0.hasSuffix("-LICENSE.txt") }) == Set(ThirdPartyLicense.allCases.map { "\($0.rawValue)-LICENSE.txt" }))
    }
}
