---
name: pending
description: List pending tasks from the project's TODO.md — one read of the file at the project root. Reports its "Open decisions" and "Remaining" items. Use when the user asks "what's pending", "list pending tasks", "show pending", "pending", or asks what is left to do.
---

# pending — List Pending Tasks From TODO.md

Report the pending work in `TODO.md` at the project root: its
`## Open decisions` and `## Remaining` sections.

## Protocol

1. Read the nearest `TODO.md` at or above the cwd, never past the git
   toplevel; outside a git repository, read only the cwd's. Inside a git
   submodule (`git rev-parse --show-superproject-working-tree` prints a
   path), start instead from the directory holding the submodule's toplevel,
   repeating while that is itself inside one, and stop at the superproject's
   toplevel. Read it once: a copy in context is not a substitute, as a cut or
   stale copy looks the same as a whole one.
2. List the open decisions and remaining items, grouped as they appear
   ("Open decisions" / "Remaining"). Trim for brevity; do not re-derive
   or editorialize beyond that.
3. A file with no items, or only the placeholder heading `# Empty todo
   list`, lists nothing: say so plainly. When no `TODO.md` is
   found, say so and name the directory the search stopped at.

## Anti-patterns

- Treating this as a task-management action. It reports only — it never
  edits `TASK.md`, `TODO.md`, or memory.
