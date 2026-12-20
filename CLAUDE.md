@AGENTS.md

## Keeping the work clean

These rules apply to every session in this repository. Write shell commands that work
in plain `zsh` and `bash`: do not rely on non-standard shell aliases or optional tools
that may not be installed everywhere. Prefer standard `git` and system tools:

| Task | Command |
| --- | --- |
| Search tracked code | `git grep -n -e <pattern> -- '*.swift'` |
| List tracked files of a kind | `git ls-files '*.swift'` |
| Files a branch changed | `git diff --name-only main...HEAD` |
| Size of a change | `git diff --shortstat main...HEAD` |
| Largest folders | `du -sh <path>/* \| sort -h \| tail` |
| Branches already merged | `git branch --merged main` |
| Worktrees in use | `git worktree list` |
| Part of a file | the Read tool with offset and limit, not `cat` |

### Where files go

- Write only inside the checkout, its worktree or the session scratch directory
  (`.scratch/` if used, ignored by git). Reports, logs, notes and screenshots stay
  there, never loose in `~/Downloads`, `~/Documents`, `~/Desktop` or `~`.
- Keep temporary files and experiment output out of the repository root and `/tmp`.
  Delete them when the task ends unless explicitly requested.
- Avoid "just in case" copies: no `*.bak`, `*-backup`, dated duplicates or extra
  clones of the repository. Use git.

### Worktrees and builds

- Make a worktree only for a task that needs one, one task per worktree, unless more
  are requested. When the work is merged or abandoned, remove the worktree and any
  build output created for it (`.build*`, DerivedData variants, `*.xcarchive`):

  ```sh
  git worktree remove <path>
  git worktree prune
  ```

- Do not leave unused build products behind.

### Size, installs and state

- Ask first, stating the size, before downloading, building or installing anything
  over 1 GB: models, toolchains, simulators, runtimes, casks or container images.
- Do not install apps, casks, formulae, login items or LaunchAgents unless asked,
  and report anything installed.
- Tests must not leave persistent state: do not write to the standard `UserDefaults`.
  Use an isolated suite and remove it in teardown.

### Processes and reporting

- Stop only the processes you started, by their id. Never kill by name.
- Run one heavy build or test run at a time; do not launch parallel heavy builds
  or scans alongside.
- When a task creates more than 500 MB on disk, state in the final message what it
  is and where it lives.
