import Foundation
import Testing
@testable import CoCo

@Suite("Typing aid")
struct TypingAidTests {

    /// What a key makes of a page. Nil when it is left to do what it always does.
    private func page(
        _ before            : String,
        step                : String = "    ",
        hasBlocksAfterColon : Bool = false,
        after key           : (TypingAid) -> TypingAid.Change?
    ) -> MarkedPage? {
        let page = MarkedPage(before)
        let aid  = TypingAid(
            text               : page.text as NSString,
            selection          : page.selections[0],
            step               : step,
            width              : 4,
            hasBlocksAfterColon: hasBlocksAfterColon
        )
        return key(aid).map { page.after($0.edits, selecting: [$0.selection]) }
    }

    @Test("A new line begins where the last one did, a step further in after what opens a block, and leaves no white behind", arguments: [
        ("|", "\n|"),
        ("ab|", "ab\n|"),
        ("a|b\n", "a\n|b\n"),
        ("c\n  a|", "c\n  a\n  |"),
        ("\ta|\n", "\ta\n\t|\n"),
        ("if a {|", "if a {\n    |"),
        ("  if a { |\n", "  if a { \n      |\n"),
        ("if a {|}", "if a {\n    |\n}"),
        ("  f(|)\n", "  f(\n      |\n  )\n"),
        ("[|)", "[\n    |)"),
        ("a: |", "a: \n|"),
        ("a\n    |", "a\n\n    |"),
        ("a\n    |b", "a\n\n    |b"),
        ("a\n  |  b", "a\n\n  |  b"),
        ("a‹bc›d", "a\n|d"),
        ("  ‹a\nb›c", "\n  |c"),
        ("é👩🏽‍💻 {|", "é👩🏽‍💻 {\n    |"),
    ])
    func newLine(before: String, after: String) {
        #expect(page(before) { $0.newLine() } == MarkedPage(after))
    }

    @Test("A colon opens a block in the languages it does that in", arguments: [
        ("if a:|", "if a:\n    |"),
        ("    if a: |", "    if a: \n        |"),
        ("a: 1|", "a: 1\n|"),
    ])
    func newLineAfterColon(before: String, after: String) {
        #expect(page(before, hasBlocksAfterColon: true) { $0.newLine() } == MarkedPage(after))
    }

    @Test("Tab goes to the next whole step, over what is selected", arguments: [
        ("|", "    |"),
        ("a|b", "a   |b"),
        ("abcd|", "abcd    |"),
        ("ab\n      |", "ab\n        |"),
        ("a‹bcdef›g", "a   |g"),
    ])
    func tab(before: String, after: String) {
        #expect(page(before) { $0.tab() } == MarkedPage(after))
        #expect(page("a|b", step: "\t") { $0.tab() } == MarkedPage("a\t|b"))
    }

    @Test("⌫ takes the white before a line back to a whole step, and both of a pair with nothing in it", arguments: [
        ("    |a", "|a"),
        ("a\n      |\n", "a\n    |\n"),
        ("   |", "|"),
        ("a(|)b", "a|b"),
        ("{|}", "|"),
        ("[|]", "|"),
    ])
    func backspace(before: String, after: String) {
        #expect(page(before) { $0.backspace() } == MarkedPage(after))
    }

    @Test("⌫ is what it always is anywhere else", arguments: [
        "|", "a|", "a    |", "    a|", "(|]", "(a|)", "‹(›)", "    ‹a›", "\t|", "  \t|", "a\n|",
    ])
    func leavesBackspace(before: String) {
        #expect(page(before) { $0.backspace() } == nil)
        #expect(page("    |", step: "\t") { $0.backspace() } == nil)
    }

    @Test("A bracket brings the other one, goes around what is selected, and goes over one that is there", arguments: [
        ("|", "(", "(|)"),
        ("a|", "[", "a[|]"),
        ("| a", "{", "{|} a"),
        ("(|)", "(", "((|))"),
        ("a|\n", "{", "a{|}\n"),
        ("a‹bc›d", "(", "a(‹bc›)d"),
        ("a‹b\nc›", "{", "a{‹b\nc›}"),
        ("(|)", ")", "()|"),
        ("[a|]", "]", "[a]|"),
    ])
    func bracket(before: String, typed: String, after: String) {
        #expect(page(before) { $0.bracket(typed) } == MarkedPage(after))
    }

    @Test("Everything else is only typed", arguments: [
        ("|a", "("), ("|\"", "["), ("(|", ")"), ("(|]", ")"), ("(‹)›", ")"), ("|", "a"), ("|", "\""), ("|", ""), ("|", "(("),
    ])
    func leaves(before: String, typed: String) {
        #expect(page(before) { $0.bracket(typed) } == nil)
    }
}
