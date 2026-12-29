#if os(macOS)
import Foundation

/// What the person is told of a file that can not be shown, or not be saved. Never what is in it, nor where it leads.
extension EditorFileProblem {

    private static func size(_ limit: Int) -> String {
        Int64(limit).formatted(.byteCount(style: .memory))
    }

    var symbol: String {
        switch self {
        case .missing       : "questionmark.folder"
        case .outsideProject: "arrow.up.right.square"
        case .notAFile      : "folder"
        case .notText       : "doc"
        case .tooLarge      : "doc.badge.ellipsis"
        case .longLine      : "arrow.left.and.right"
        case .notPermitted  : "lock"
        case .busy          : "clock"
        case .failed        : "exclamationmark.triangle"
        }
    }

    // MARK: Instead of a file

    var title: String {
        switch self {
        case .missing       : "File not found"
        case .outsideProject: "Outside this project"
        case .notAFile      : "Not a file"
        case .notText       : "Not a text file"
        case .tooLarge      : "Too large to show"
        case .longLine      : "Lines too long to show"
        case .notPermitted  : "No permission to read it"
        case .busy          : "Still being written"
        case .failed        : "Can’t open the file"
        }
    }

    var message: String {
        switch self {
        case .missing       : "It was moved, renamed or deleted"
        case .outsideProject: "CoCo opens only files in the project’s folder, and this one is somewhere else"
        case .notAFile      : "There is no text in it to show"
        case .notText       : "CoCo shows text in UTF-8. Another app may be able to open it"
        case .tooLarge(let limit):
            "CoCo opens text files of up to \(Self.size(limit)). Another app may be able to open it"
        case .longLine      : "It has a line of more than \(EditorFileStore.lineLimit.formatted()) characters. Another app may be able to open it"
        case .notPermitted  : "This file is not for CoCo to read"
        case .busy          : "Another app is writing this file. Try again in a moment"
        case .failed(let words): words
        }
    }

    /// Whether another app may do better with it.
    var opensElsewhere: Bool {
        switch self {
        case .outsideProject, .notText, .tooLarge, .longLine: true
        case .missing, .notAFile, .notPermitted, .busy, .failed: false
        }
    }

    // MARK: Over the text of an open one

    var bannerTitle: String {
        switch self {
        case .missing                                           : "Deleted on disk"
        case .outsideProject, .notAFile                         : "Moved on disk"
        case .notText, .tooLarge, .longLine                     : "Changed on disk"
        case .notPermitted, .busy, .failed                      : "Can’t save the file"
        }
    }

    var bannerMessage: String {
        switch self {
        case .missing       : "The file is gone. Its text is still here, and can be written again."
        case .outsideProject: "The file is not in the project any more. Its text is still here, and is not saved."
        case .notAFile      : "There is something else where the file was. Its text is still here, and is not saved."
        case .notText       : "What is in the file now is not text. The text from before is still here, and is not saved."
        case .tooLarge      : "What is in the file now is too large to show. The text from before is still here, and is not saved."
        case .longLine      : "The file has lines now that are too long to show. The text from before is still here, and is not saved."
        case .notPermitted  : "CoCo is not allowed to write it. Your text is still here."
        case .busy          : "Another app is writing it. Your text is still here."
        case .failed(let words): "\(words). Your text is still here."
        }
    }
}
#endif
