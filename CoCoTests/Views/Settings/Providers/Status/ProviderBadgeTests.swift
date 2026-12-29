#if os(macOS)
import AppKit
import Testing
@testable import CoCo

@Suite("Provider badge")
struct ProviderBadgeTests {

    @Test("An agent stands as it was found, and a test is the newer word on it", arguments: [
        (ProviderAvailability.ready, ProviderTest?.none, ProviderBadge.ready),
        (.ready, .checking, .checking),
        (.ready, .connected, .connected),
        (.ready, .signInRequired, .signInRequired),
        (.ready, .failed(message: "no"), .failed),
        (.needsLogin, nil, .signInRequired),
        (.needsLogin, .connected, .connected),
        (.missing, nil, .notFound),
        // It was removed since it was tested.
        (.missing, .connected, .notFound),
        (.notExecutable, nil, .notRunnable),
        (.notConfigured, nil, .notSetUp),
    ])
    func agents(availability: ProviderAvailability, test: ProviderTest?, badge: ProviderBadge) {
        #expect(ProviderBadge(availability: availability, test: test) == badge)
    }

    @Test("One that chats go through now is connected, unless there is a newer word on it")
    func live() {
        #expect(ProviderBadge(availability: .ready, test: nil, isLive: true) == .connected)
        #expect(ProviderBadge(availability: .ready, test: .signInRequired, isLive: true) == .signInRequired)
        #expect(ProviderBadge(availability: .missing, test: nil, isLive: true) == .notFound)
        #expect(ProviderBadge(availability: .needsLogin, test: nil, isLive: true) == .signInRequired)
    }

    @Test("Each has a symbol the system knows, and no colour is alone in telling faults apart")
    func symbols() {
        for badge in ProviderBadge.allCases {
            #expect(NSImage(systemSymbolName: badge.symbol, accessibilityDescription: nil) != nil, "\(badge.symbol)")
        }
        let faults = ProviderBadge.allCases.filter(\.needsAttention)
        #expect(Set(faults.map(\.symbol)).count == faults.count)
        #expect(ProviderBadge.connected.symbol != ProviderBadge.ready.symbol)
    }

    private func badge(
        isEnabled: Bool = true,
        address  : String = "http://localhost:8317",
        keyOrigin: String? = nil,
        state    : CLIProxyConnectionState? = nil,
        needsKey : Bool = false
    ) -> ProviderBadge {
        var configuration = CLIProxyConfiguration()
        configuration.isEnabled     = isEnabled
        configuration.baseURLString = address
        configuration.keyOrigin     = keyOrigin
        return ProviderBadge(configuration: configuration, state: state ?? configuration.restingState, needsKey: needsKey)
    }

    @Test("A server is told apart when it is off, not there, waiting for a key or answering")
    func servers() {
        #expect(badge(address: "") == .notSetUp)
        #expect(badge(isEnabled: false) == .disabled)
        #expect(badge() == .on)
        #expect(badge(state: .checking) == .checking)
        #expect(badge(state: .connected(models: [])) == .connected)
        #expect(badge(state: .failed(message: "no")) == .failed)
        #expect(badge(needsKey: true) == .keyRequired)
        #expect(badge(keyOrigin: "http://localhost:8317", needsKey: true) == .on)
    }

    @Test("A key given for another server is told first, whatever a test says, unless the server is off")
    func originMismatch() {
        let other = "https://example.com:443"
        #expect(badge(keyOrigin: other) == .originMismatch)
        #expect(badge(keyOrigin: other, needsKey: true) == .originMismatch)
        #expect(badge(keyOrigin: other, state: .connected(models: [])) == .originMismatch)
        #expect(badge(isEnabled: false, keyOrigin: other) == .disabled)
    }

    @Test("What needs the person has a colour, and what is simply not there has none")
    func colors() {
        #expect(ProviderBadge.allCases.filter(\.needsAttention) == [.signInRequired, .keyRequired, .originMismatch, .notRunnable, .failed])
        #expect(ProviderBadge.allCases.filter(\.isAbsent) == [.notFound, .notSetUp])
        for badge in ProviderBadge.allCases where badge.isAbsent { #expect(badge.color == nil) }
        #expect(ProviderBadge.disabled.color == nil)
        #expect(Set(ProviderBadge.allCases.map(\.title)).count == ProviderBadge.allCases.count)
    }
}
#endif
