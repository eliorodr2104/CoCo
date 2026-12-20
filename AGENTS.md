# Coding agents

These instructions define the structure, engineering standards and workflow rules
for working in `CoCo`. They do not authorize commits, pushes or remote changes.
Respect explicit task limits, including requests to leave work uncommitted.

## Structure

Before adding, moving, renaming or deleting a file, folder, type, dependency or test,
keep changes aligned with the project layout:

- The app roots stay fixed under `CoCo/{Core,Engine,Models,Views,Components,Assets.xcassets}`.
  New code goes in its component's folder, named consistently across every root
  (for example `Models/Conversation`, `Engine/Conversation`, `Views/Conversation/Transcript`,
  `Views/Conversation/Composer`), and in a part subfolder when a component has several parts.
  Tests mirror the source tree when added.
- One type per file, named after the type. When a file grows past roughly 1,000 lines,
  split logical sections into `Type+Part.swift` extensions beside it, keeping stored
  properties and initializers in `Type.swift`.
- Concrete services are built only in the composition root (`MyApp`, `ShellView` or a
  dedicated app model); everything else receives collaborators through its initializer
  or SwiftUI environment values, and views read view models or state objects.
- Keep AppKit-backed files guarded with `#if os(macOS)` where appropriate so the
  multiplatform project settings remain clean.
- Respect project concurrency defaults (`SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`,
  `SWIFT_APPROACHABLE_CONCURRENCY = YES`, `SWIFT_UPCOMING_FEATURE_MEMBER_IMPORT_VISIBILITY = YES`).
  Mark pure value types and off-main-thread helpers explicitly as `nonisolated` and `Sendable`.

## Work ownership

- Use clear branch names scoped to a single change. Use a separate worktree only when
  a task needs isolation, and remove it along with its build output once merged or abandoned.
  Preserve unrelated changes; do not share a working branch.
- Keep each change focused on one task and small enough to review in full. Split large
  changes into coherent, independently buildable steps.
- Do not push directly to the default branch or merge without explicit approval.
  Do not add automatic coauthor trailers or invented attribution. Read the full diff
  before any selective staging.
- Before handing back work that changed code, ensure a human can understand every changed
  file and clearly explain behavior changes, verification steps and any remaining limits.

## Verification and handoff

- Run the required build and test checks for what changed. Report exact commands and
  outcomes; distinguish pass, failure, skipped and inconclusive results. Do not claim
  runtime or UI behavior that was not actually verified.
- Do not add compiler warnings. Fix warnings in the files you touch, never suppress
  one just to pass a build, and list any that remain in the handoff.
- Check changes that touch UI paths for main-thread hangs: keep text measurement,
  Markdown parsing, thumbnail generation and heavy I/O off the main actor.
- Include measured evidence for performance claims. Do not claim live coverage from
  unit tests alone.
- For UI or UX changes, verify the rendered states when possible and state clearly
  which states were inspected versus left unverified.
- In the handoff, summarize changed behavior, verification, remaining limits and any
  required human action.

## Code Review Rules

When reviewing changes in `CoCo`:

- Report only P0 and P1 issues, each with file and line.
  - P0: loses data, breaks security or permissions, or crashes a primary flow.
  - P1: breaks documented behavior, hangs the main thread, breaks actor isolation, or
    leaves risky logic without verification.
- Check high-risk areas with extra care: persistence, concurrency/isolation boundaries,
  file attachments and pasteboard handling, permissions, build settings and agent-rule files.
- Look for these first: heavy work added to a UI path on the main thread, new `as!`,
  `fatalError`, or untyped `throws`, new compiler warnings, accidental actor-isolation
  changes, and tests that write to the standard `UserDefaults`.
- State what was not verified. Do not approve or merge implicitly.

## Repository guides

- [README.md](README.md) — project overview, bridges, layout, and build command.
- [docs/onboarding/ACP_SETUP.md](docs/onboarding/ACP_SETUP.md) — ACP/CLI bridge matrix, discovery, auth, and live verification.
- [docs/roadmap/ARCHITECTURE_AUDIT.md](docs/roadmap/ARCHITECTURE_AUDIT.md) — architecture roadmap and failure modes.
- [docs/issues/INDEX.md](docs/issues/INDEX.md) — milestone backlog and acceptance criteria.
