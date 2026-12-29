import Foundation

/// User-configurable presentation preferences for the transcript and composer.
nonisolated struct ConversationPreferences: Sendable, Hashable {

    var bodyPointSize: Double
    var fontFamily: String
    var showsTimes: Bool
    var opensToolSteps: Bool
    var sendsWithCommandReturn: Bool

    init(
        bodyPointSize: Double = 14,
        fontFamily: String = "",
        showsTimes: Bool = true,
        opensToolSteps: Bool = false,
        sendsWithCommandReturn: Bool = false
    ) {
        self.bodyPointSize = bodyPointSize
        self.fontFamily = fontFamily
        self.showsTimes = showsTimes
        self.opensToolSteps = opensToolSteps
        self.sendsWithCommandReturn = sendsWithCommandReturn
    }
}
