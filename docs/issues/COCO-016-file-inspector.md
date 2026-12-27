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

Let people read and edit the project's files without leaving the chat, and never lose what either side wrote.

## Design Notes

- **Two modes.** `Chat | Files` in the toolbar (`⌘⇧E`) swaps the middle of the window between the chat and a tabbed editor, and the sidebar between the chats and the project's files. In `Files` the chat moves into `Details` as `Main Chat`, a tab without a close button. It is the same `ConversationViewModel` in both places.
- **Quick preview.** In `Chat` a file link opens in `Details`, on its line and only to be read. `Open in Editor` goes to the same line in `Files`. Web and mail links stay external, and so do pictures, films, PDFs and archives.
- **Editor.** [CodeEditTextView](https://github.com/CodeEditApp/CodeEditTextView) lays out the text and takes the typing, behind [EditorSurface](../../CoCo/Core/Editor/EditorSurface.swift). Six files import it: [CodeEditorSurface](../../CoCo/Views/Editor/CodeEditorSurface.swift), [CodeTextView](../../CoCo/Views/Editor/CodeTextView.swift), [ConflictCards](../../CoCo/Views/Editor/ConflictCards.swift), [EditorRows](../../CoCo/Views/Editor/EditorRows.swift), [LineNumbers](../../CoCo/Views/Editor/LineNumbers.swift) and [SearchMarks](../../CoCo/Views/Editor/SearchMarks.swift). Each names the faults of version 0.12.1 that it works around. Colors, line numbers, search and replace, indentation, comments, the `⌥` word keys, help with new lines and brackets, matching brackets and the guard around undo are CoCo's own. Nothing folds.
- **Colors.** A file looks as a code block of it does in the chat, in all six themes: [CodeTokenizer](../../CoCo/Views/Conversation/Transcript/Markdown/CodeTokenizer.swift) finds the words for both, and both have the palette of [TranscriptColors](../../CoCo/Views/Conversation/Transcript/Style/TranscriptColors.swift). [CodeReader](../../CoCo/Engine/Editor/CodeReader.swift) reads the whole text beside the main thread after every edit, and until it is done the colors go along with their words. In Swift a keyword is told from a name that only looks like one, as in `glassEffect(.regular, in: .capsule)`, `.default` or `open()`. `Details` shows the chat without the vibrancy of that column, which made its text paler than the editor's.
- **Grammars.** In Swift, C and JSON a [tree-sitter](https://github.com/tree-sitter/tree-sitter) grammar tells the reader what is a comment and what a string, so quotes within `\( )`, raw strings and regular expressions come out right. [EditorGrammar](../../CoCo/Models/Editor/EditorGrammar.swift) names what the grammars themselves get wrong and works around it. [EditorGrammarRegistry](../../CoCo/Core/Editor/EditorGrammarRegistry.swift) is asked for it once a text in the language is read. [BundledGrammars](../../CoCo/Engine/Editor/BundledGrammars.swift) is the only one there is, and nothing is fetched; one that fetches would take its place in [ShellView](../../CoCo/Views/Shell/ShellView.swift). Any other language is told by its words alone, and one CoCo has no words for has colors for its comments, strings and numbers. The badge beside the tabs says so.
- **Reading the text.** Whoever keeps the text or reads it elsewhere takes `NSTextStorage.snapshot`. What `string` gives shares its characters with the storage: on macOS 27.3 later edits changed it, or ended the app as it was read.
- **Line ends and composed words.** A file with Windows line ends has plain ones in the editor and is written as it was. Outside changes wait while an input method is in the middle of a word.
- **Saving.** Typing is saved after a pause of 500 ms, and after 3 s at most. [FileWriteGate](../../CoCo/Engine/Editor/FileWriteGate.swift) lets one operation at a time at each file. Each write looks again at where the file really is and at its SHA-256, and once more right before it swaps the new file in with one `renamex_np`, so a file that changed in between is merged first. Whoever writes in the 0.1 ms of the swap itself gets their text back.
- **Changes from outside.** [LineMerge](../../CoCo/Core/Editor/LineMerge.swift) brings three texts together line by line: the last one both sides had, the editor's, and the one on disk. Changes to different lines come together without a question. Lines that both sides changed stop the saving of that file. A card under them shows what is in the file, with `Accept Agent` and `Keep Mine`, or `Accept External` where no agent is at work. Each place is chosen for itself, and `⌘Z` takes back what was accepted.
- **An agent that writes from an older text.** One that writes all of a file from what it read before the last save takes back the lines typed since. Nothing tells that from lines it deleted on purpose, or from a `git checkout`, so it counts as its change. `⌘Z` undoes all of that change, and each part of it is kept as a hunk for a per-hunk undo to come.
- **Limits.** UTF-8 text of up to 5 MB, in lines of up to 10,000 characters. Anything else gets a note and `Open in Default App`.
- **For agent presence and inline comments.** [EditorDocument](../../CoCo/Engine/Editor/EditorDocument.swift) keeps each outside change as an [EditorHunk](../../CoCo/Models/Editor/EditorHunk.swift) with its agent, its text before and after, and a range that follows later edits. `lastAgentRanges`, `conflictedRanges` and `activeLines` give the same as lines, and `CodeEditorSurface.frame(of:)` as a place on screen. What is drawn over the text floats in its scroll view, as the cards and the line numbers do: the text view takes every click on itself. `CodeTextView.onMenu` adds to the menu of a right click. It is asked from AppKit's `willOpenMenu(_:with:)`, since the package does not let anyone override `menu(for:)`.

## Acceptance Criteria

- [x] A file link opens the same approved file and optional line from the pointer, the keyboard and its VoiceOver action. Web and mail links stay external. Transcript selection, scroll position and composer content are as they were once the file is closed.
- [x] The resolved path is checked before reading and again before each write. Links that lead out of the project, missing files, binaries, invalid UTF-8 and files that are too large get a note that shows nothing of what is in them.
- [x] A file that can't be written opens only to be read. Undo, `⌘S`, saving on close and on quit, conflicts and a question before a change is lost all work, and no outside change is overwritten without being asked for.
- [x] Going between `Chat` and `Files` keeps the running turn, the draft with its attachments, the selection and the scroll position.
- [ ] VoiceOver, Reduce Motion, Reduce Transparency and Increase Contrast are checked in the signed app, along with typing and scrolling at 120 Hz.
- [x] Every package in the app has a license that allows it to be there, with its notice under `Settings > About`.

## Files

- Models and merge: [Core/Editor](../../CoCo/Core/Editor), [Models/Editor](../../CoCo/Models/Editor).
- Disk, documents and file tree: [Engine/Editor](../../CoCo/Engine/Editor).
- Views: [Views/Editor](../../CoCo/Views/Editor), [Views/Sidebar/Files](../../CoCo/Views/Sidebar/Files), [DetailsColumn.swift](../../CoCo/Views/Shell/DetailsColumn.swift), [WorkspaceModePicker.swift](../../CoCo/Views/Shell/Toolbar/WorkspaceModePicker.swift).
- Composition: [ShellModel+Editor.swift](../../CoCo/Views/Shell/ShellModel+Editor.swift), [ShellView.swift](../../CoCo/Views/Shell/ShellView.swift).

## Verification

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
