import Foundation
import Testing
@testable import CoCo

@Suite("What a terminal's program may ask for")
struct SwiftTermBridgeTests {

    @Test("Only links to the web open")
    func links() {
        #expect(SwiftTermBridge.webURL("https://example.com/a?b=c")?.host() == "example.com")
        #expect(SwiftTermBridge.webURL("HTTP://example.com") != nil)
        for link in ["file:///Applications/Calculator.app", "/bin/ls", "ssh://host", "x-apple.systempreferences:", "a b"] {
            #expect(SwiftTermBridge.webURL(link) == nil, "\(link)")
        }
    }

    @Test("Only a folder on this Mac is where the shell is")
    func directories() {
        #expect(SwiftTermBridge.localDirectory("file:///tmp/a%20b")?.path(percentEncoded: false) == "/tmp/a b/")
        #expect(SwiftTermBridge.localDirectory("file://\(SwiftTermBridge.machineName())/tmp") != nil)
        #expect(SwiftTermBridge.localDirectory("file://server.example/tmp") == nil)
        #expect(SwiftTermBridge.localDirectory("https://localhost/tmp") == nil)
    }
}
