import Foundation
import Synchronization
@testable import CoCo

/// A server that exists only in this process: it answers what it is told to and keeps what it was asked.
nonisolated final class StubServer: Sendable {

    enum Reply: Sendable {
        case answer(status: Int = 200, headers: [String: String] = [:], body: Data = Data())
        case stream(status: Int = 200, headers: [String: String] = [:], chunks: [Data])
        case redirect(to: String)
        case failure(URLError.Code)
        case silence
    }

    typealias Handler = @Sendable (URLRequest) -> Reply

    private struct Record {
        var reply   : Reply?
        var handler : Handler?
        var requests: [URLRequest] = []
    }

    private static let records = Mutex<[String: Record]>([:])

    private let host = "\(UUID().uuidString.lowercased()).test"

    var address: String { "https://\(host)" }

    var requests: [URLRequest] {
        Self.records.withLock { $0[host]?.requests ?? [] }
    }

    init(_ reply: Reply) {
        Self.records.withLock { $0[host] = Record(reply: reply, handler: nil) }
    }

    init(handler: @escaping Handler) {
        Self.records.withLock { $0[host] = Record(reply: nil, handler: handler) }
    }

    convenience init(models: [String]) {
        self.init(.answer(body: Self.list(models)))
    }

    deinit {
        _ = Self.records.withLock { $0.removeValue(forKey: host) }
    }

    func reply(_ reply: Reply) {
        Self.records.withLock {
            $0[host]?.handler = nil
            $0[host]?.reply = reply
        }
    }

    func handler(_ handler: @escaping Handler) {
        Self.records.withLock {
            $0[host]?.reply = nil
            $0[host]?.handler = handler
        }
    }

    static func body(of request: URLRequest) -> Data? {
        if let body = request.httpBody { return body }
        guard let stream = request.httpBodyStream else { return nil }
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        while stream.hasBytesAvailable {
            let count = stream.read(&buffer, maxLength: buffer.count)
            if count <= 0 { break }
            data.append(buffer, count: count)
        }
        return data
    }

    static func list(_ ids: [String]) -> Data {
        let entries = ids.map { ["id": $0, "object": "model", "owned_by": "test"] }
        return (try? JSONSerialization.data(withJSONObject: ["object": "list", "data": entries])) ?? Data()
    }

    /// Reaches stub servers only: any other address fails without leaving the process.
    static func client(timeout: TimeInterval = 10) -> CLIProxyClient {
        CLIProxyClient(
            session         : CLIProxyClient.makeSession(timeout: timeout, protocolClasses: [StubURLProtocol.self]),
            streamingSession: CLIProxyClient.makeStreamingSession(requestTimeout: timeout, protocolClasses: [StubURLProtocol.self])
        )
    }

    static func session(timeout: TimeInterval = 10) -> URLSession {
        CLIProxyClient.makeSession(timeout: timeout, protocolClasses: [StubURLProtocol.self])
    }

    fileprivate static func receive(_ request: URLRequest) -> Reply {
        let entry: (Handler?, Reply?)? = records.withLock { records in
            guard let host = request.url?.host(), records[host] != nil else { return nil }

            records[host]?.requests.append(request)
            return (records[host]?.handler, records[host]?.reply)
        }
        guard let entry else { return .failure(.cannotFindHost) }
        if let handler = entry.0 { return handler(request) }
        return entry.1 ?? .silence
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
            case .stream(let status, let headers, let chunks):
                guard let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: headers) else { return }
                client.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
                for chunk in chunks {
                    client.urlProtocol(self, didLoad: chunk)
                }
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
