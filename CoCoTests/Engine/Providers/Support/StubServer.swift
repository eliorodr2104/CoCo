import Foundation
import Synchronization
@testable import CoCo

/// A server that exists only in this process: it answers what it is told to and keeps what it was asked.
nonisolated final class StubServer: Sendable {

    enum Reply: Sendable {
        case answer(status: Int = 200, headers: [String: String] = [:], body: Data = Data())
        case redirect(to: String)
        case failure(URLError.Code)
        case silence
    }

    private struct Record {
        var reply   : Reply
        var requests: [URLRequest] = []
    }

    private static let records = Mutex<[String: Record]>([:])

    private let host = "\(UUID().uuidString.lowercased()).test"

    var address: String { "https://\(host)" }

    var requests: [URLRequest] {
        Self.records.withLock { $0[host]?.requests ?? [] }
    }

    init(_ reply: Reply) {
        Self.records.withLock { $0[host] = Record(reply: reply) }
    }

    convenience init(models: [String]) {
        self.init(.answer(body: Self.list(models)))
    }

    deinit {
        _ = Self.records.withLock { $0.removeValue(forKey: host) }
    }

    func reply(_ reply: Reply) {
        Self.records.withLock { $0[host]?.reply = reply }
    }

    static func list(_ ids: [String]) -> Data {
        let entries = ids.map { ["id": $0, "object": "model", "owned_by": "test"] }
        return (try? JSONSerialization.data(withJSONObject: ["object": "list", "data": entries])) ?? Data()
    }

    /// Reaches stub servers only: any other address fails without leaving the process.
    static func client(timeout: TimeInterval = 10) -> CLIProxyClient {
        CLIProxyClient(session: CLIProxyClient.makeSession(timeout: timeout, protocolClasses: [StubURLProtocol.self]))
    }

    fileprivate static func receive(_ request: URLRequest) -> Reply {
        records.withLock { records in
            guard let host = request.url?.host(), records[host] != nil else { return .failure(.cannotFindHost) }

            records[host]?.requests.append(request)
            return records[host]?.reply ?? .silence
        }
    }
}

nonisolated final class StubURLProtocol: URLProtocol {

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        guard let client, let url = request.url else { return }

        switch StubServer.receive(request) {
            case .answer(let status, let headers, let body):
                guard let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: headers) else { return }
                client.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
                client.urlProtocol(self, didLoad: body)
                client.urlProtocolDidFinishLoading(self)
            case .redirect(let address):
                guard let target = URL(string: address),
                      let response = HTTPURLResponse(url: url, statusCode: 302, httpVersion: nil, headerFields: ["Location": address]) else { return }
                var next = request
                next.url = target
                client.urlProtocol(self, wasRedirectedTo: next, redirectResponse: response)
                client.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
                client.urlProtocolDidFinishLoading(self)
            case .failure(let code):
                client.urlProtocol(self, didFailWithError: URLError(code))
            case .silence:
                break
        }
    }
}
