import Foundation
import Testing
@testable import CoCo

@Suite("What is said under the agent's message")
struct TranscriptWordingTests {

    private let date = Date(timeIntervalSince1970: 1_000_000)

    @Test("The time comes before how the turn ended, parted as everything else is", arguments: [
        (.completed, 4, "Finished · 4s"), (.stopped, 65, "Stopped · 1m 05s"), (.failed, nil, "Failed"),
    ] as [(TranscriptItem.TurnEnding, TimeInterval?, String)])
    func footer(ending: TranscriptItem.TurnEnding, duration: TimeInterval?, words: String) {
        let turn = TurnStatus(ending: ending, duration: duration)
        #expect(TranscriptWording.footer(at: date, turn: turn) == "\(TranscriptWording.time(date)) · \(words)")
        // With no times shown, and before the turn has ended.
        #expect(TranscriptWording.footer(at: nil, turn: turn) == words)
        #expect(TranscriptWording.footer(at: date, turn: nil) == TranscriptWording.time(date))
        #expect(TranscriptWording.footer(at: nil, turn: nil) == nil)
    }

    @Test("VoiceOver says them in the same order, and no time where none is shown")
    func spoken() {
        var item = TranscriptItem(id: .message(UUID()), kind: .assistantReply(text: "Done.", isInterrupted: false), date: date, authorID: UUID(), continuesGroup: false)
        item.turn = TurnStatus(ending: .completed, duration: 4)
        func label(showsTime: Bool) -> String {
            TranscriptWording.accessibilityLabel(for: item, assistantName: "CoCo", content: "Done.", showsTime: showsTime)
        }
        #expect(label(showsTime: true) == "CoCo, Done., \(TranscriptWording.time(date)) · Finished · 4s")
        #expect(label(showsTime: false) == "CoCo, Done., Finished · 4s")
    }
}
