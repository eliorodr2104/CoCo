import Foundation
import Testing
@testable import CoCo

struct CLIProxyEndpointTests {

    @Test("An address is brought to one form, and /v1 is never there twice", arguments: [
        ("http://127.0.0.1:8317", "http://127.0.0.1:8317/v1/models", "http://127.0.0.1:8317"),
        ("  http://127.0.0.1:8317/\n", "http://127.0.0.1:8317/v1/models", "http://127.0.0.1:8317"),
        ("http://localhost:8317/v1", "http://localhost:8317/v1/models", "http://localhost:8317"),
        ("http://localhost:8317/v1//", "http://localhost:8317/v1/models", "http://localhost:8317"),
        ("HTTP://LocalHost", "http://localhost/v1/models", "http://localhost:80"),
        ("http://[::1]:8317/v1/", "http://[::1]:8317/v1/models", "http://[::1]:8317"),
        ("https://Proxy.Example.com", "https://proxy.example.com/v1/models", "https://proxy.example.com:443"),
        ("https://example.com:8443/team/v1", "https://example.com:8443/team/v1/models", "https://example.com:8443"),
        ("https://example.com/apiv1", "https://example.com/apiv1/v1/models", "https://example.com:443"),
    ])
    func normalizes(_ typed: String, models: String, origin: String) throws {
        let endpoint = try CLIProxyEndpoint(typed)
        #expect(endpoint.url(for: "models").absoluteString == models)
        #expect(endpoint.origin == origin)
        #expect(try CLIProxyEndpoint(endpoint.baseURL.absoluteString) == endpoint)
    }

    @Test("What is unsafe or makes no sense is refused", arguments: [
        ("", CLIProxyEndpoint.Problem.invalid),
        ("localhost:8317", .invalid),
        ("127.0.0.1:8317", .invalid),
        ("http://", .invalid),
        ("https:///v1", .invalid),
        ("http://localhost:0", .invalid),
        ("https://example.com:99999", .invalid),
        ("https://exa mple.com", .invalid),
        ("https://exa%6Dple.com", .invalid),
        ("http://localhost\\@example.com", .invalid),
        ("ftp://localhost", .schemeUnsupported),
        ("file:///etc/passwd", .schemeUnsupported),
        ("http://example.com", .insecureRemote),
        ("http://192.168.1.4:8317", .insecureRemote),
        ("http://localhost.example.com", .insecureRemote),
        ("http://127.0.0.1.example.com", .insecureRemote),
        ("http://localhost@example.com", .credentialsInURL),
        ("https://me:secret@example.com", .credentialsInURL),
        ("https://@example.com", .credentialsInURL),
        ("https://example.com?key=1", .extraParts),
        ("https://example.com/#a", .extraParts),
        ("https://example.com/?", .extraParts),
    ])
    func refuses(_ typed: String, problem: CLIProxyEndpoint.Problem) {
        #expect(throws: problem) { try CLIProxyEndpoint(typed) }
        #expect(problem.localizedDescription == problem.errorDescription)
    }
}
