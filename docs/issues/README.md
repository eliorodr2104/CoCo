# CoCo issue database

[Milestones and issues](INDEX.md) · [Blank issue](TEMPLATE.md) · [Architecture roadmap](../roadmap/ARCHITECTURE_AUDIT.md)

One Markdown file represents one independently verifiable outcome. YAML frontmatter is the source of truth. The index is a manually maintained view. This is a local planning database with no external tracker synchronization.

## Creating and maintaining an issue

1. Copy the template. Allocate the next unused three-digit ID, starting with `COCO-001`. Never reuse or renumber an ID.
2. Name the file `COCO-NNN-short-kebab-slug.md`. Keep the filename stable when the display title changes.
3. Replace all placeholders. Use the same ID and title in the heading. Describe the observed behavior, an outcome, edge cases and evidence that would prove the change.
4. Link each existing file with a relative path from this directory, for example [ShellView.swift](../../CoCo/Views/Shell/ShellView.swift). Put proposed paths in code spans until they exist.
5. Link prerequisites in the body and list their IDs in `dependencies`. Keep the graph acyclic. Use `[]` when independent. A dependency blocks completion. State any useful parallel work in Design Notes.
6. Add exactly one linked row to [INDEX.md](INDEX.md) under the matching milestone. Keep status, priority, title, labels and points synchronized when editing. Update the count on addition. Check Markdown links and parse the YAML before handoff.

## Fields

| Field | Convention |
| --- | --- |
| `id`, `title` | Stable ID and a short verb-led outcome. Quote titles in YAML. |
| `status` | Backlog, Todo, In Progress or Done. |
| `priority` | P0 blocks a safe release of the affected flow. P1 covers a core workflow gap. P2 improves a working path or adds substantial utility. P3 is optional exploration. |
| `milestone` | M1 through M5, as named in the index. A milestone groups work. Dependencies determine order. |
| `labels` | Lowercase YAML list of affected areas. Reuse index labels such as acp, providers, mcp, storage, permissions, transcript and accessibility. |
| `estimate` | Relative points. 1 for a contained change, 2 for a small integration, 3 for several components, 5 for a lifecycle or data boundary. Split larger proposals. Points are planning estimates. |
| `dependencies` | List of existing issue IDs. List only direct prerequisites. |

Backlog means proposed or awaiting prerequisites. Todo means ready to take. Move to In Progress when implementation starts. A blocked issue keeps its current status and records the blocker and next action under Verification. Move to Done only after required criteria have evidence. Reopen if a required check regresses. The initial priorities and sequencing are recommendations, with no owner or release commitment implied.

## Engineering rules

Apply the [project instructions](../../AGENTS.md) to every issue. The Files section identifies starting points. Trace callers, test fixtures and configuration again before editing.

- Keep one type per matching file under the existing component roots. Split large types into adjacent `Type+Part.swift` extensions. Mirror the source layout in tests.
- Construct services in `MyApp`, `ShellView` or the app model. Inject collaborators. Views read state and express intent.
- Respect default MainActor isolation. Keep UI updates there. Mark pure cross-actor values and helpers `nonisolated` and `Sendable` as appropriate. Isolate mutable I/O in actors. Keep parsing, measurement, thumbnail work and heavy I/O off MainActor. Guard AppKit with `#if os(macOS)`.
- Surface typed failures and cancellation. Check sandbox access and capabilities before promising an action. Keep secrets and private payloads out of examples, logs and fixtures.
- Use isolated temporary stores and defaults suites with teardown. Record exact commands, outcomes, warnings, inspected UI states and unverified cases. Report signed-app and live-provider evidence separately from fixture results. No ticket authorizes a push, release or change in permissions.

## Reading verification

Unchecked boxes and imperative verification steps describe future checks. For completed work add the tested revision if available, exact configuration, observed results and remaining limits. Include measurements before claiming a performance improvement.
