import Foundation
import Testing
@testable import CoCo

/// Every server here is a `StubServer`: nothing reaches the network.
struct CLIProxyClientTests {

    nonisolated private static let key = "sk-test-9f3a"

    private func error(
        from server: StubServer,
        key        : String? = nil,
        timeout    : TimeInterval = 10
    ) async throws -> CLIProxyError? {
        let endpoint = try CLIProxyEndpoint(server.address)
        do {
            _ = try await StubServer.client(timeout: timeout).models(at: endpoint, key: key)
            return nil
        } catch {
            return error
        }
    }

    @Test("Models are asked for once, with the key only when there is one", arguments: [nil, key])
    func request(key: String?) async throws {
        let server = StubServer(models: ["b", "a", "b"])
        let models = try await StubServer.client().models(at: CLIProxyEndpoint(server.address + "/v1/"), key: key)
        #expect(models.map(\.id) == ["a", "b"])

        let request = try #require(server.requests.first)
        #expect(server.requests.count == 1)
        #expect(request.httpMethod == "GET")
        #expect(request.url?.absoluteString == server.address + "/v1/models")
        #expect(request.value(forHTTPHeaderField: "Authorization") == key.map { "Bearer \($0)" })
    }

    @Test("An error tells the status, never the key nor what the server wrote", arguments: [
        (401, CLIProxyError.unauthorized(status: 401, sentKey: true)),
        (403, .unauthorized(status: 403, sentKey: true)),
        (404, .http(status: 404)),
        (500, .http(status: 500)),
    ])
    func status(_ status: Int, expected: CLIProxyError) async throws {
        let server = StubServer(.answer(status: status, body: Data("private \(Self.key)".utf8)))
        let error  = try #require(try await error(from: server, key: Self.key))
        #expect(error == expected)
        #expect(error.localizedDescription.contains("\(status)"))
        #expect(!error.localizedDescription.contains(Self.key))
        #expect(!error.localizedDescription.contains("private"))
    }

    @Test("A redirect is not followed, so the key stays with its server")
    func redirect() async throws {
        let other  = StubServer(models: ["a"])
        let server = StubServer(.redirect(to: other.address + "/v1/models"))
        #expect(try await error(from: server, key: Self.key) == .redirected)
        #expect(other.requests.isEmpty)
    }

    @Test("An answer past the limit is refused, whether or not it says its size")
    func oversized() async throws {
        let limit = CLIProxyClient.maximumAnswerSize
        #expect(try await error(from: StubServer(.answer(body: Data(count: limit + 1)))) == .tooLarge)
        #expect(try await error(from: StubServer(.answer(headers: ["Content-Length": "\(limit + 1)"]))) == .tooLarge)
        #expect(try await error(from: StubServer(.answer(body: Data(count: limit)))) == .notAModelList)
    }

    @Test("A server that never answers is given up on")
    func timeout() async throws {
        #expect(try await error(from: StubServer(.silence), timeout: 0.3) == .timedOut)
        #expect(try await error(from: StubServer(.failure(.timedOut))) == .timedOut)
    }

    @Test("A server that is not there, or is not a proxy")
    func unusable() async throws {
        #expect(try await error(from: StubServer(.failure(.cannotConnectToHost))) == .unreachable(.cannotConnectToHost))
        #expect(try await error(from: StubServer(.answer(body: Data("<html>".utf8)))) == .notAModelList)
    }

    @Test("The session keeps nothing and waits a bounded time")
    func session() {
        let configuration = CLIProxyClient.makeSession().configuration
        #expect(configuration.timeoutIntervalForRequest == 10)
        #expect(configuration.timeoutIntervalForResource == 10)
        #expect(configuration.urlCache == nil)
        #expect(configuration.httpCookieStorage == nil)
        #expect(configuration.urlCredentialStorage == nil)
    }
}
