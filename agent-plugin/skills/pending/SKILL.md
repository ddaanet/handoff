---
name: pending
description: List pending tasks from the project's TODO.md — one read of the file at the project root. Reports its "Open decisions" and "Remaining" items. Use when the user asks "what's pending", "list pending tasks", "show pending", "pending", or asks what is left to do.
---

# pending — List Pending Tasks From TODO.md

Report the pending work in `TODO.md` at the project root: its
`## Open decisions` and `## Remaining` sections.

## Protocol

1. Read `TODO.md` at the project root once. A copy in context is not a
   substitute: a cut or stale copy looks the same as a whole one.
2. List the open decisions and remaining items, grouped as they appear
   ("Open decisions" / "Remaining"). Trim for brevity; do not re-derive
   or editorialize beyond that.
3. An absent or empty file lists nothing: say so plainly.

## Anti-patterns

- Treating this as a task-management action. It reports only — it never
  edits `TASK.md`, `TODO.md`, or memory.
