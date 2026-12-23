import Foundation

/// Why a message was not sent with its files.
nonisolated enum AttachmentError: Error, Equatable, LocalizedError {

    case missing(String)
    case unreadable(String)

    var errorDescription: String? {
        switch self {
            case .missing(let name):
                "“\(name)” is no longer where it was, so the message was not sent. Attach it again and resend."
            case .unreadable(let name):
                "CoCo cannot read “\(name)”, so the message was not sent. Check its permissions or remove it."
        }
    }
}
