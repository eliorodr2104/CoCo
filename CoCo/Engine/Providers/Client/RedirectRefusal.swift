import Foundation

/// Stops at a redirect, so that an API key only ever goes to the server it was given for.
nonisolated final class RedirectRefusal: NSObject, URLSessionTaskDelegate {

    // The `async` form of this method crashes the compiler (Swift of Xcode 27.3).
    func urlSession(
        _ session                 : URLSession,
        task                      : URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request        : URLRequest,
        completionHandler         : @escaping @Sendable (URLRequest?) -> Void
    ) {
        completionHandler(nil)
    }
}
