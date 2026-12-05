---
name: pending
description: List pending tasks from the session's already-loaded context — no tool calls while the frame is in context. Reports the current task frame's "Open decisions" and "Remaining" items as loaded. Use when the user asks "what's pending", "list pending tasks", "show pending", "pending", or asks what is left to do.
---

# pending — List Pending Tasks From Context

Report the pending work already visible in context: the `## Open decisions`
and `## Remaining` sections of the task frame. The frame is in context in one
of two ways: the host's session-start hook or the project's AGENTS.md puts
`TASK.md` and `TODO.md` in context, or the session read both at its first
prompt. Make **no tool calls** — this is a read of what is already in context, not of the files on disk —
except when context does not hold the current list (steps 1 and 2).

## Protocol

1. Find the list in context: the `TASK.md`/`TODO.md` content in the rules or
   read at the session's first prompt, or any checkpoint output since.
2. Read `TODO.md` at the project root instead, and take the open decisions and
   remaining items from it, when any of these holds:
   - context holds no content of `TODO.md` (a literal `@[...](TODO.md)` line
     is not content), or not the whole list;
   - the list was edited after it was loaded (rules content loads at the start
     of each turn, a first-prompt read once);
   - the list came from a first-prompt read and a `/compact` has run since
     (the compacted summary tells the next turn to re-read `TASK.md` and
     `TODO.md`).

   An absent file lists nothing. Otherwise context is current however short it
   looks.
3. List the open decisions and remaining items, grouped as they appear
   ("Open decisions" / "Remaining"). Trim for brevity; do not re-derive
   or editorialize beyond that.
4. If nothing is in context and neither file is in play, say so plainly
   rather than guessing.

## Anti-patterns

- Reading `TASK.md` or `TODO.md` to double-check a list that steps 1 and 2
  take from context. The point is a zero-cost report of what is already
  loaded.
- Treating this as a task-management action. It reports only — it never
  edits `TASK.md`, `TODO.md`, or memory.
