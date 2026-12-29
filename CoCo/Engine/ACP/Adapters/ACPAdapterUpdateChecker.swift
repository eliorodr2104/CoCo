#if os(macOS)
import Foundation

/// Asks npm which version of an adapter is its newest. It only reads: nothing is installed, and nothing about this Mac
/// is sent. Whatever goes wrong, no newer version is known.
actor ACPAdapterUpdateChecker {

    typealias Fetch = @Sendable (URL) async throws -> Data

    /// The one the app uses, so that what npm answered outlives the pane that asked.
    static let shared = ACPAdapterUpdateChecker()

    private let lifetime: Duration
    private let fetch   : Fetch
    private var answers : [String: (version: ACPAdapterVersion, at: ContinuousClock.Instant)] = [:]
    /// The questions under way, shared by whoever asks the same meanwhile.
    private var asking  : [String: Task<ACPAdapterVersion?, Never>] = [:]

    init(
        lifetime: Duration = .seconds(6 * 60 * 60),
        fetch   : @escaping Fetch = ACPAdapterUpdateChecker.read
    ) {
        self.lifetime = lifetime
        self.fetch    = fetch
    }

    /// Nil when it is not known for certain. Only an answer is kept: a failure is asked about again the next time.
    func latestVersion(of package: String) async -> ACPAdapterVersion? {
        if let answer = answers[package], answer.at.duration(to: .now) < lifetime { return answer.version }
        if let question = asking[package] { return await question.value }
        guard let url = Self.url(for: package) else { return nil }

        let question = Task { [fetch] in
            (try? await fetch(url)).flatMap { Self.version(of: package, in: $0) }
        }
        asking[package] = question
        let version = await question.value
        asking[package] = nil
        if let version { answers[package] = (version, .now) }
        return version
    }

    /// Where npm tells about the newest version of `package`. The slash of a scoped name is part of the name.
    nonisolated static func url(for package: String) -> URL? {
        guard package.wholeMatch(of: /(?:@[a-z0-9\-~][a-z0-9\-._~]*\/)?[a-z0-9\-~][a-z0-9\-._~]*/) != nil else { return nil }

        return URL(string: "https://registry.npmjs.org/\(package.replacing("/", with: "%2F"))/latest")
    }

    /// Nil unless the answer is about that very package, and gives a whole version.
    nonisolated static func version(of package: String, in data: Data) -> ACPAdapterVersion? {
        struct Release: Decodable {
            let name   : String
            let version: String
        }

        guard let release = try? JSONDecoder().decode(Release.self, from: data), release.name == package else { return nil }

        return ACPAdapterVersion(release.version)
    }

    private static let session = CLIProxyClient.makeSession(timeout: 5)

    @concurrent
    static func read(_ url: URL) async throws -> Data {
        var request = URLRequest(url: url)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let (data, response) = try await session.data(for: request, delegate: RedirectRefusal())
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }

        return data
    }
}
#endif
