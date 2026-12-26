#if os(macOS)
import Foundation
import Testing
@testable import CoCo

@Suite("CLIProxyAPI in Settings")
struct CLIProxySectionsTests {

    private let now = Date(timeIntervalSince1970: 1_750_000_000)

    private func configuration(
        isDirect: Bool,
        others  : [Bool]
    ) -> CLIProxyConfiguration {
        var configuration = CLIProxyConfiguration()
        configuration.baseURLString    = "https://example.com"
        configuration.connectsDirectly = isDirect
        configuration.accounts = configuration.effectiveAccounts + others.enumerated().map { index, isEnabled in
            CLIProxyAccount(id: "\(index)", label: "\(index)", baseURLString: "https://\(index).example.com", isEnabled: isEnabled)
        }
        return configuration
    }

    @Test("Who answers can be chosen only when chats go straight to more than one account that is on")
    func routing() {
        #expect(!configuration(isDirect: false, others: []).canChooseRouting)
        #expect(!configuration(isDirect: false, others: [true]).canChooseRouting)
        #expect(!configuration(isDirect: true, others: []).canChooseRouting)
        #expect(!configuration(isDirect: true, others: [false, false]).canChooseRouting)
        #expect(configuration(isDirect: true, others: [true]).canChooseRouting)
        #expect(configuration(isDirect: true, others: [false, true]).canChooseRouting)
    }

    @Test("The key is not handed to command line tools unless somebody turns that on")
    func exportIsOff() {
        #expect(!CLIProxyConfiguration().effectiveExportEnvKeyToCLIs)
    }

    @Test("Each footer is one short line that tells what holds now")
    func footers() {
        let account = CLIProxyAccountLimits.sample("a", readAt: now)
        func snapshot(age: TimeInterval, error: String? = nil) -> CLIProxyLimitsSnapshot {
            CLIProxyLimitsSnapshot(
                endpointOrigin       : "https://example.com:443",
                managementVersion    : .v8,
                serverRoutingStrategy: nil,
                accounts             : [account],
                summary              : CLIProxyLimitsParser.summarize(accounts: [account], at: now),
                fetchedAt            : now.addingTimeInterval(-age),
                error                : error
            )
        }
        let footers = [
            CLIProxyRoutingSection.footer(for: configuration(isDirect: true, others: [])),
            CLIProxyRoutingSection.footer(for: configuration(isDirect: false, others: [])),
            CLIProxyLimitsSection.footer(for: nil, at: now),
            CLIProxyLimitsSection.footer(for: snapshot(age: 5), at: now),
            CLIProxyLimitsSection.footer(for: snapshot(age: 5_000, error: "no"), at: now),
        ]
        #expect(Set(footers).count == footers.count)
        #expect(footers[3].hasSuffix("Read just now."))
        #expect(footers[4].hasSuffix("from 1h 23m ago."))
        for footer in footers {
            #expect(!footer.contains("\n") && !footer.contains("—") && footer.count <= 90, "\(footer.count): \(footer)")
        }
    }
}
#endif
