---
id: COCO-016
title: "Edit project files beside the chat"
status: In Progress
priority: P1
milestone: M3
labels: [editor, transcript, permissions]
estimate: 5
dependencies: [COCO-012]
---

# COCO-016 · Edit project files beside the chat

[M3 · File Inspector & In-App Terminal](INDEX.md) · [Engineering rules](README.md#engineering-rules) · [Architecture roadmap](../roadmap/ARCHITECTURE_AUDIT.md)

Depends on [COCO-012](COCO-012-workspace-identity.md).

## Problem

File links in the transcript opened in another app, and a project's files could not be read or changed next to the conversation. A person and an agent also work on the same file at the same time, so an editor that asks about the whole file at each outside change would ask all the time.

## Goal

Let people read and edit the project's files without leaving the chat, see what an agent does in them, take back any part of it, and talk about lines where they are. Never lose what either side wrote.

## Design Notes

- **Two modes.** `Chat | Files` in the toolbar (`⌘⇧E`) swaps the middle of the window between the chat and a tabbed editor, and the sidebar between the chats and the project's files. In `Files` the chat moves into `Details` as `Main Chat`, a tab without a close button. It is the same `ConversationViewModel` in both places.
- **Quick preview.** In `Chat` a file link opens in `Details`, on its line and only to be read. `Open in Editor` goes to the same line in `Files`. Web and mail links stay external, and so do pictures, films, PDFs and archives.
- **Editor.** [CodeEditTextView](https://github.com/CodeEditApp/CodeEditTextView) lays out the text and takes the typing, behind [EditorSurface](../../CoCo/Core/Editor/EditorSurface.swift). Seven files import it: [CodeEditorSurface](../../CoCo/Views/Editor/Surface/CodeEditorSurface.swift), [CodeTextView](../../CoCo/Views/Editor/Surface/CodeTextView.swift), [EditorRows](../../CoCo/Views/Editor/Surface/EditorRows.swift), [HunkMarks](../../CoCo/Views/Editor/Changes/HunkMarks.swift), [LineCards](../../CoCo/Views/Editor/Changes/LineCards.swift), [LineNumbers](../../CoCo/Views/Editor/Surface/LineNumbers.swift) and [SearchMarks](../../CoCo/Views/Editor/Search/SearchMarks.swift). Each names the faults of version 0.12.1 that it works around. Colors, line numbers, search and replace, indentation, comments, the `⌥` word keys, help with new lines and brackets, matching brackets and the guard around undo are CoCo's own. Nothing folds.
- **Colors.** A file looks as a code block of it does in the chat, in all six themes: [CodeTokenizer](../../CoCo/Views/Conversation/Transcript/Markdown/CodeTokenizer.swift) finds the words for both, and both have the palette of [TranscriptColors](../../CoCo/Views/Conversation/Transcript/Style/TranscriptColors.swift). [CodeReader](../../CoCo/Engine/Editor/Syntax/CodeReader.swift) reads the whole text beside the main thread after every edit, and until it is done the colors go along with their words. In Swift a keyword is told from a name that only looks like one, as in `glassEffect(.regular, in: .capsule)`, `.default` or `open()`. `Details` shows the chat without the vibrancy of that column, which made its text paler than the editor's.
- **Grammars.** In Swift, C and JSON a [tree-sitter](https://github.com/tree-sitter/tree-sitter) grammar tells the reader what is a comment and what a string, so quotes within `\( )`, raw strings and regular expressions come out right. [EditorGrammar](../../CoCo/Models/Editor/Syntax/EditorGrammar.swift) names what the grammars themselves get wrong and works around it. [EditorGrammarRegistry](../../CoCo/Core/Editor/EditorGrammarRegistry.swift) is asked for it once a text in the language is read. [BundledGrammars](../../CoCo/Engine/Editor/Syntax/BundledGrammars.swift) is the only one there is, and nothing is fetched; one that fetches would take its place in [ShellView](../../CoCo/Views/Shell/ShellView.swift). Any other language is told by its words alone, and one CoCo has no words for has colors for its comments, strings and numbers.
- **Reading the text.** Whoever keeps the text or reads it elsewhere takes `NSTextStorage.snapshot`. What `string` gives shares its characters with the storage: on macOS 27.3 later edits changed it, or ended the app as it was read.
- **Line ends and composed words.** A file with Windows line ends has plain ones in the editor and is written as it was. Outside changes wait while an input method is in the middle of a word.
- **Saving.** Typing is saved after a pause of 500 ms, and after 3 s at most. [FileWriteGate](../../CoCo/Engine/Editor/Document/FileWriteGate.swift) lets one operation at a time at each file. Each write looks again at where the file really is and at its SHA-256, and once more right before it swaps the new file in with one `renamex_np`, so a file that changed in between is merged first. Whoever writes in the 0.1 ms of the swap itself gets their text back.
- **Changes from outside.** [LineMerge](../../CoCo/Core/Editor/Diff/LineMerge.swift) brings three texts together line by line: the last one both sides had, the editor's, and the one on disk. Changes to different lines come together without a question. Lines that both sides changed stop the saving of that file. A card under them shows what is in the file, with `Accept Agent` and `Keep Mine`, or `Accept External` where no agent is at work. Each place is chosen for itself, and `⌘Z` takes back what was accepted. A caret in lines that others write anew stays a caret, in its line and on its words where those are still there.
- **An agent that writes from an older text.** One that writes all of a file from what it read before the last save takes back the lines typed since. Nothing tells that from lines it deleted on purpose, or from a `git checkout`, so it counts as its change, without a warning. `⌘Z` undoes all of that change, and `Undo` on a card one part of it.
- **What was just written.** [EditorDocument](../../CoCo/Engine/Editor/Document/EditorDocument.swift) keeps each outside change as an [EditorHunk](../../CoCo/Models/Editor/Text/EditorHunk.swift) with its agent, its text before and after, and a range that follows later edits. Its lines shine for 4 s from when they can be seen, and fade in 1.2 s. The light goes from the theme's accent to some of the agent's own color, and has only the accent where nobody knows who wrote. A dot on the tab and in the file tree lasts as long. [HunkGlow](../../CoCo/Engine/Editor/Document/HunkGlow.swift) has a task only while something is about to go out, and the fade is Core Animation's. With Reduce Motion the light comes and goes at once. [EditorThemeMapper](../../CoCo/Engine/Editor/Syntax/EditorThemeMapper.swift) makes it as strong as the code on it allows.
- **Undo of one change.** Under each change is a card with who made it, `Undo`, and a button to keep it. `⌘⌥Z` takes back the change at the caret, or goes to the next one when the caret is in none. The menu of a right click has both, and `N changes` beside the tabs goes from one to the next or keeps them all. [HunkInverse](../../CoCo/Core/Editor/Diff/HunkInverse.swift) is the merge that brought the change in, the other way around. What a person typed on other lines stays, lines both changed are as before, and `⌘Z` brings all of it back. The result is saved through the same gate as typing. [HunkHistory](../../CoCo/Core/Editor/Diff/HunkHistory.swift) knows which change lies over which, so an agent that goes back to its own lines can be undone step by step. It keeps the last 64 of a file. Those older than 10 minutes go as the next change comes, and one that was undone, kept or deleted goes at once.
- **Comments on lines.** `+` beside a line, `Comment on Lines` in the menu of a right click, or `⌘⌥C`. A comment is a [MessageQuote](../../CoCo/Models/Conversation/Composer/MessageQuote.swift) with a [CodeAnchor](../../CoCo/Models/Editor/Text/CodeAnchor.swift): the file, the lines, the code, and the SHA-256 of the text they were in. `Send` has it go at once, or as soon as the agent is done. `Add to Batch` (`⌘↩`) puts it with the quotes of the next message. [CommentPlace](../../CoCo/Core/Editor/Diff/CommentPlace.swift) finds its lines again after each edit. With less than half of their words left it is `Outdated`, on the card, in the chat and for the agent. A click elsewhere closes a field with nothing new in it, as it does the card of a quote, and leaves one open that has words nobody was told of yet.
- **Answers under the lines.** Of several comments in one message each has a mark, as in `[#3f9a]`, and [QuoteDelivery](../../CoCo/Engine/Conversation/QuoteDelivery.swift) asks the agent to begin each answer with it. [CommentReplies](../../CoCo/Engine/Conversation/CommentReplies.swift) cuts the answer at the marks while it comes in, and each part shows under its lines. The chat has all of it, marks included, as they are in the message too. A comment that went alone needs no mark: the whole answer is its own. Where an agent leaves out the marks, the cards say that it answered in the chat.
- **The card of a comment.** On [EditorCommentCard](../../CoCo/Views/Editor/Comments/EditorCommentCard.swift) what the person wrote is on a ground of its own, the one a passage has on the card of a quote. Under that are a line with what became of it and what can be done, and then the answer, on the card itself. The buttons that send have the theme's accent, made dark or pale enough for their words. `trash` takes a comment out of the next message, or its card out of the editor and leaves it in the chat. While the agent is at it three dots hop beside its name, and a light crosses the card from left to right. Core Animation plays both ([CommentMotionView](../../CoCo/Views/Editor/Comments/CommentMotionView.swift)), and only while the card can be seen: not once the answer is there, the card is scrolled away or its window is covered. With Reduce Motion the dots stand still, and there is no light.
- **What floats over the text.** Cards and line numbers are in its scroll view, since the text view takes every click on itself, and [LineCards](../../CoCo/Views/Editor/Changes/LineCards.swift) has room made for the cards under their lines. [LineNumbers](../../CoCo/Views/Editor/Surface/LineNumbers.swift) keeps the outer 18 points for breakpoints: the number of a line becomes the `+` in its own place, right of them. A card takes some 4 ms to make, so of many that come into sight two are made in a frame, with room for all of them from the start. `CodeTextView.onMenu` adds to the menu of a right click. It is asked from AppKit's `willOpenMenu(_:with:)`, since the package does not let anyone override `menu(for:)`.
- **Limits.** UTF-8 text of up to 5 MB, in lines of up to 10,000 characters. Anything else gets a note and `Open in Default App`. Changes and comments are those of files open in a tab, for as long as the app runs. A comment in a draft is saved with it.

## Acceptance Criteria

- [x] A file link opens the same approved file and optional line from the pointer, the keyboard and its VoiceOver action. Web and mail links stay external. Transcript selection, scroll position and composer content are as they were once the file is closed.
- [x] The resolved path is checked before reading and again before each write. Links that lead out of the project, missing files, binaries, invalid UTF-8 and files that are too large get a note that shows nothing of what is in them.
- [x] A file that can't be written opens only to be read. Undo, `⌘S`, saving on close and on quit, conflicts and a question before a change is lost all work, and no outside change is overwritten without being asked for.
- [x] Going between `Chat` and `Files` keeps the running turn, the draft with its attachments, the selection and the scroll position.
- [x] What an agent writes in an open file is lit for a few seconds, with a dot on its tab and in the file tree. Code in it reads at 4.5 to 1 or more in all 12 palettes. Nothing runs before the light comes or once it is out.
- [x] Each change can be undone by itself, from the pointer, the keyboard and a menu. What a person typed on other lines stays, also where an agent wrote all of a file from an older text.
- [x] A comment on lines goes at once or with others in the next message, follows its lines, and says so once they are other ones. Its answer comes in under them and in the chat. What moves on its card until then does so only while that can be seen.
- [ ] Live agents of each provider begin their answers with the marks they are asked for.
- [ ] VoiceOver, Reduce Motion, Reduce Transparency and Increase Contrast are checked in the signed app, along with typing and scrolling at 120 Hz.
- [x] Every package in the app has a license that allows it to be there, with its notice under `Settings > About`.

## Files

- Models and merge: [Core/Editor](../../CoCo/Core/Editor), [Models/Editor](../../CoCo/Models/Editor).
- Disk, documents, comments and file tree: [Engine/Editor](../../CoCo/Engine/Editor).
- Comments in messages and answers: [Engine/Conversation](../../CoCo/Engine/Conversation), [ConversationViewModel+Comments.swift](../../CoCo/Views/Conversation/ConversationViewModel+Comments.swift), [RowPreparation+Comments.swift](../../CoCo/Views/Conversation/Transcript/Rows/Preparation/RowPreparation+Comments.swift).
- Views: [Views/Editor](../../CoCo/Views/Editor), [Views/Sidebar/Files](../../CoCo/Views/Sidebar/Files), [DetailsColumn.swift](../../CoCo/Views/Shell/Details/DetailsColumn.swift), [WorkspaceModePicker.swift](../../CoCo/Views/Shell/Toolbar/WorkspaceModePicker.swift).
- Composition: [ShellModel+Editor.swift](../../CoCo/Views/Shell/ShellModel+Editor.swift), [ShellView.swift](../../CoCo/Views/Shell/ShellView.swift).

## Verification

### The light, `Undo` and comments

Checked on 2026-12-28 on top of `d291897`, not yet committed, with Xcode 27.3 on macOS 27.3 and an M4.

**Automated.**

- The commands under `The editor` run 1,677 tests in 295 suites in Debug and 1,655 in 291 in Release. None fails. Six are skipped, as before: they need accounts of the providers.
- An agent wrote four times over its own lines and those beside them, with lines typed in between, and all of it was taken back in any order: 1.5 million rounds of that ended with the text from before. In 1.2 million edits by others, each with a caret or a selection somewhere in the text, no caret became a selection or left its lines, and no end of either came to be within a character. The programs for both are not in the repository.
- A clean Release build with the flags of `release-dmg.yml` has no warning of the compiler.

**Contrast.** The least there is of any agent, at any place in its light. `Caret` is code in the light where the line of the caret is over it, and `Outline` is the line around the light on the theme's ground.

| Theme | Dark: text | Code | Caret | Outline | Light: text | Code | Caret | Outline |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Graphite | 10.90 | 5.85 | 5.08 | 4.65 | 12.19 | 5.09 | 4.56 | 3.24 |
| Gruvbox | 9.80 | 5.24 | 4.51 | 4.86 | 12.16 | 5.07 | 4.54 | 3.04 |
| Monokai | 9.82 | 5.25 | 4.52 | 3.94 | 12.08 | 5.03 | 4.51 | 3.16 |
| Nord | 9.85 | 5.28 | 4.54 | 5.64 | 12.14 | 5.06 | 4.53 | 3.03 |
| Solarized | 9.83 | 5.25 | 4.54 | 3.57 | 12.13 | 5.06 | 4.53 | 3.04 |
| Tokyo Night | 9.77 | 5.23 | 4.50 | 5.22 | 12.09 | 4.51 | 5.18 | 3.00 |

A selection covers the light, and code in it keeps the 3.5 to 1 it had. The code of a comment in the person's bubble reads at 4.54 to 1 or more in all 12 palettes.

On the card of a comment, the least of the 12 palettes, at rest and where the light is strongest:

| On the card | At rest | In the light |
| --- | ---: | ---: |
| The person's words, on their ground | 8.16 | 6.94 |
| What became of them | 6.63 | 6.07 |
| The answer | 9.75 | 8.30 |
| The words of a button that sends | 4.74 | 4.74 |

Code in an answer has a ground of its own, which the light is behind.

**Rendered.** At 2x, in a window that is not on screen, in Graphite and Tokyo Night, light and dark: the light with its dots, changes with their cards, the text once one of them was undone, the button beside a line, the field of a comment, two comments in the next message, the same two in the chat and with an agent at them, an answer as it comes in and once it is there, and a comment whose lines are gone. The dots and the light of a card were caught midway. Each state of that card was also looked at by itself in those four, those up to the answer in all 12 palettes, and in Graphite also in an editor of 330 points.

**Measured in Release.** Medians in ms of 480 keys each, with the layout and the drawing, in a window of 800 by 900 points. The changes are on every fourth line, so that many of them are in sight.

| Swift text | Key | No changes | 64 changes | 64 that shine | 64 and 3 comments |
| --- | --- | ---: | ---: | ---: | ---: |
| 100,000 characters | Letter | 1.2 | 1.3 | 1.5 | 1.5 |
| | Return | 3.3 | 3.7 | 4.1 | 3.2 |
| | `⌫` | 3.0 | 3.5 | 4.1 | 3.0 |
| 900,000 characters | Letter | 1.5 | 1.5 | 1.6 | 1.6 |
| | Return | 3.5 | 4.2 | 4.8 | 2.5 |
| | `⌫` | 2.9 | 3.8 | 4.5 | 2.6 |

With no changes in a file a key takes as long as before: 15 runs of each version in turn gave 1.2 and 1.2 for a letter, 3.0 and 2.9 for Return, and 2.5 and 2.5 for `⌫` in 100,000 characters. 64 changes that come in at once hold the main thread for 16 to 31 ms at a time, 48 at most, and `Undo` of one for 5 to 7 ms, 11 at most. Of 1,800 cards of changes and 300 of comments none was left once it was gone from the text.

What moves on the cards of comments costs the app itself nothing that could be told from rest: with three agents at it, six animations in all, the main thread was busy for 1.9 to 2.8 ms of each second, and for 1.9 to 2.4 ms with nothing moving. That is of a Debug build, and leaves out what the system does to draw them.

| Arm64 app, signed ad hoc | `d291897` | With these | Difference |
| --- | ---: | ---: | ---: |
| `CoCo.app`, bytes in its files | 25,733,356 | 26,213,084 | +479,728 |
| Its program alone | 22,079,120 | 22,558,848 | +479,728 |
| DMG, `DMG_SKIP_LAYOUT=1` | 11,978,844 | 12,224,871 | +246,027 |

Both were built on the same Mac with the same flags, which leave the names of symbols out of the program. Images of the same app differ by some 40 bytes, and one of four was 37 KB larger.

**Not checked.** Real agents that are asked for the marks, a real agent at work in a file that is open, real input methods, and the other open criteria above.

### The editor

Checked on 2026-12-28 on top of `e6a2b97` (v0.0.5), not yet committed, with Xcode 27.3 on macOS 27.3 and an M4.

**Automated.**

- `xcodebuild test -project CoCo.xcodeproj -scheme CoCo -destination "platform=macOS,arch=arm64" -only-testing:CoCoTests -skipPackagePluginValidation -onlyUsePackageVersionsFromResolvedFile CODE_SIGNING_ALLOWED=NO` runs 1,490 tests in 274 suites. One fails, `UsageHomeCenteringTests/full()`, as it does in v0.0.5 on any day but a Saturday. `75367ca` on `main` sets it right: with these changes on top of that commit all 1,535 tests in 283 suites pass.
- The same tests in Release pass, 1,468 in 270 suites. They need `-configuration Release ENABLE_TESTABILITY=YES` and leave out `UsagePoolScopeTests.swift` and `DebugPreviewStateTests.swift`, which use types of the Debug build. Run them before a release: one fault of Replace All was only there in optimized code.
- Random typing, keys, undo, outside edits and answers to conflicts, 3,700 rounds in short texts, 580 in texts of about 12,000 to 130,000 characters and 4,400 of undo alone, never ended the app, cut a character in two or left a caret or a line out of place. Undo led back to the first text and redo to the last. In the long ones the colors in sight were those a new editor gives.
- An agent that writes all the time while a person saves lost a line in 5 of 300 runs of 60 saves, and in 3 of 2,000 since a file is looked at once more right before the swap.
- In 2,639 Swift files, of this repository and of the packages, the chat and the editor color all but 537 lines alike, and all but 9 in 3,371 C files of the packages and the macOS SDK. Those Swift lines have raw strings, quotes within `\( )` or regular expressions, which take a grammar to tell, and the editor has them right. Of the 85,000 keywords colored in this repository 5 are names.
- A clean Release build with the flags of `release-dmg.yml` has no warning, neither of the compiler nor of `dsymutil`. Its log names `Running SwiftLint for CodeEditTextView` as failed and goes on: the plug-in of that package looks for a folder it never makes. `DISABLE_SWIFTLINT=1` in the environment leaves it out.

The programs for the random edits, the race and the comparisons are not in the repository.

**Rendered.** At 2x, in a window that is not on screen. In Graphite, light and dark: the same SwiftUI code in a block of the chat and in the editor side by side, the quick preview, `Files`, the search, a conflict, the notes for binary, too large and outside files, a project without a folder, the picker, and `About` with its licenses. `Files` in Tokyo Night Dark and Solarized Light too. Laid over each other, the text of the block and that of the editor differ by no more than 2 of 255 in any pixel, in all 12 palettes.

**Measured in Release.** Medians in ms, with the layout and the drawing, in a window of 800 by 900 points.

| Text | Letter | Return | `⌫` | Outside edit | Scrolled by 90 pt |
| --- | ---: | ---: | ---: | ---: | ---: |
| Swift, 10,000 characters | 2.3 | 2.4 | 2.3 | 2.9 | 2.0 |
| Swift, 100,000 | 1.7 | 2.3 | 2.5 | 3.0 | 2.7 |
| Swift, 900,000 | 2.1 | 2.9 | 2.9 | 3.6 | 3.6 |
| Swift, 4,900,000 | 2.0 | 2.8 | 3.0 | 3.5 | 3.1 |
| Markdown, 45,000 | 1.5 | 2.3 | 2.2 | 2.4 | 2.4 |
| Markdown in long wrapped lines, 100,000 | 3.3 | 4.3 | 4.3 | 1.7 | 1.7 |
| JSON, 100,000 | 1.7 | 3.0 | 2.6 | 4.0 | 3.8 |

A file of 100,000 characters is on screen 9 to 23 ms after it is read, and one of 4.9 million after 55 ms. Replacing 30,678 words in 900,000 characters takes 0.13 s, and 167,040 in 4.9 million 0.77 s. The first arrow key after typing takes 15 ms in 900,000 characters and 63 ms in 4.9 million.

| Arm64 app, signed ad hoc | v0.0.5 | With the editor | Difference |
| --- | ---: | ---: | ---: |
| `CoCo.app`, bytes in its files | 38,415,201 | 50,101,644 | +11,686,443 |
| Its program alone | 34,828,112 | 46,447,408 | +11,619,296 |
| DMG, `DMG_SKIP_LAYOUT=1` | 13,556,687 | 16,209,971 | +2,653,284 |

Both were built on the same Mac with the same flags. The three grammars are 4.8 MB of it, Swift's alone 4.2 MB, and names of symbols 4.1 MB, which the release build leaves in the program.

**Not checked.** Everything under the open criteria above, real input methods, a real agent writing a file that is open, and a build on the `xcode-27` runner.
