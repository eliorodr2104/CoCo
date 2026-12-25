import Foundation

/// What finds, downloads and installs a new version of the app. It says how that goes through `onEvent`, and waits to be
/// told to go on: `UpdateController` asks Sparkle, tests and the Debug menu make it up.
@MainActor
protocol SoftwareUpdating: AnyObject {

    var onEvent: ((UpdateEvent) -> Void)? { get set }

    /// When a new version was last looked for, by whatever launch.
    var lastCheck: Date? { get }

    /// Begins looking for new versions by itself, now and then.
    func start() throws(UpdateError)

    /// Looks for one now, because somebody asked.
    func check()

    /// Yes to what was last offered: downloads what was found, or restarts into what is ready.
    func proceed()

    /// Stops a check or a download.
    func cancel()
}
