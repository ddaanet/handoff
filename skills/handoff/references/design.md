# handoff — Design Notes

Condensed rationale. Full design doc is <https://github.com/ddaanet/handoff/blob/main/docs/design.md>; the
dated write-time records of design changes up to 2026-10-31 are in
<https://github.com/ddaanet/handoff/tree/changelog-archive/docs/changelog>.

## The residual

Structured-handoff SOTA (Amp handoff, jdhodges' CLAUDE.md +
HANDOVER.md pattern) captures seven fields: Goal, Status, Context,
Decisions, Avoid, Open questions, Next step.

Three are handled by auto-memory:

| Field | Handled by |
|---|---|
| Context (durable) | auto-memory (`MEMORY.md`) |
| Decisions (durable) | auto-memory (feedback files) |
| Avoid | auto-memory (feedback files) |

Status is derivable from state (code and `git status`).

That leaves three fields only the agent can fill, kept as two: Goal and Next
step fold into the current task, and Open questions are the open decisions.

- **Current task** — what was in progress, where it stands and the next
  concrete action, in at most 1000 characters of prose
- **Open decisions** — unmade choices some work still waits on

These are the irreducible residual. **Current task** lives alone in
`TASK.md` — a snapshot of a moment, agent-authored from the template in
the skill body and written whole by `handoff-checkpoint`, which holds it to 1000
characters of prose. **Open decisions** lives in `TODO.md`, alongside the
**remainder** below: both are open questions the agent keeps revisiting over
a session, so both belong in the scratch list it edits directly all session
(FR4) rather than in the snapshot — a decision that resolves or changes shape
mid-session is corrected there on the spot, not carried stale to the next
checkpoint. Both are plain tracked files in the project root. Next session, a
`SessionStart(startup|clear)` hook assembles the frame in memory — a
timestamp header plus the inlined task and todo content — and injects it
into context. No generated file, no `@`-ref or project-CLAUDE.md setup
required.

Both the remainder of a task list and an open decision look derivable —
and the *finished* half of the former is, from `git log`, so that half is
dropped. The open half of either is not: reconstructing it after a
compaction means the model inferring, from a paraphrase, which items are
still outstanding or which choice is still unmade, and that inference
fails silently, by redoing finished work or re-litigating a settled
decision. Reconstructable-by-harness (`git status`, files touched) is free
and correct; reconstructable-only-by-inference is neither. The undone half
of a task list, like an unmade decision, is judgment — not state.

## Why no verbatim transcript or file list

The frame is the task and todo files; the transcript is never read.
Reproducing prior exchanges verbatim
read as *memory* rather than as a report about a past session, and
manufactured false continuity — a fresh session narrating a prior
session's work as its own. The two irreducible fields already carry the
"where we left off" seam in report register, so the transcript was a
redundant second capture in the one register that does the harm. The
per-session file list is likewise dropped: the honest working set is
the harness's own `gitStatus` block at load time, current after the
prior session's commits landed. See
<https://github.com/ddaanet/handoff/blob/changelog-archive/docs/changelog/2026-07-17-task-frame-drops-transcript.md>.

## Why markdown template, not JSON schema

An earlier iteration used a JSON marker (`current_task` +
`open_decisions`) that a `compose.py` script merged with extracted
content into the final markdown. It worked, but required:

- A JSON schema for the marker
- A PostToolUse validator hook to catch schema drift at write time
- A compose step that translated typed fields into markdown prose

Replaced by a markdown template in `SKILL.md`. The agent writes prose
directly in its own voice. No schema, no translation — the loader just
inlines each file's contents under one header. The checkpoint checks two
properties of the task's prose, its length and the absence of a list, and
nothing of the template's structure.

Trade-off: markdown is softer than JSON, but the template is fixed and
the skill's anti-patterns section guards against drift. The agent's
natural output quality is higher when writing prose than when filling
JSON fields.

## Why read-time assembly rather than a generated file

Inline extraction (skill body has the agent assemble the frame after
writing) puts mechanical work back on the agent. Skipping that.

An earlier iteration generated a `handoff.md` at write time and
committed it next to the task file — a non-versioned twin that also
baked the verbatim last-N prompts into git history, and froze the
scrape at handoff time (when the tail of the transcript is just the
"save handoff" request itself).

Instead the frame is assembled at *read* time. `SessionStart` reads the
two files and prepends a timestamp header. Nothing generated, nothing
committed but the two agent-authored files.

## What is guarded

Neither file is. `TASK.md` is replaced whole or cleared to its placeholder
at every boundary, as the payload says, and `TODO.md` is the agent's own scratch list
(FR4), so a direct edit of either is an ordinary edit, and nothing stages
them: they are tracked like any file and ride the next commit. The one
checkpoint-only file is the `.claude/autodrive` sentinel (FR3), which names
the transition the mod carries out when the turn ends; a `PreToolUse(Write|Edit)` guard
denies a direct write that resolves to it, in this project or another.
