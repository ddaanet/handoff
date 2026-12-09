# The write path

Part of [handoff — Design](../design.md).

The dated records named here are in the `changelog-archive` tag's
`docs/changelog/`.

## The seam

`TASK.md` and `TODO.md`, in the project root, are the durable side. Both are
plain tracked files: nothing is gitignored, nothing is force-added, and no hook
stages them. Both are injected at `SessionStart`, task first, under one
timestamp header, verbatim but for `TODO.md` items cut to fit the hook-output
limit, which a closing pointer line then names (below) — the *frame*,
assembled in memory by `handoff_frame()` in `scripts/_lib_frame.sh` (reached
through `_lib.sh`) and shared by the two loaders so the two transitions cannot
drift.

- **`TASK.md`** — `## Current task` alone: the task in hand and where it
  stands, as prose. Authored whole, or cleared to its placeholder, by the checkpoint at
  either boundary. A snapshot of a moment.
- **`TODO.md`** — `## Open decisions` when any remain, plus `## Remaining`,
  open items only. A scratch list the agent edits directly all session; the
  wrap-up only folds in the final remainder. A ledger, not a snapshot — open
  decisions live here rather than in the task file because they get revisited
  and resolved mid-session, same as any other open item. A project that
  already keeps a `TODO.md` shares it with the plugin, and a list already in
  another shape keeps its shape.

The frame carries no session id, no transcript, no file list, and no
commit/push status. The working set comes from the harness's own
`gitStatus` block at load time.

A file is part of the frame only when it has a body: something left once
blank lines and ATX headings are taken out, a heading being markdown's own —
so a shebang, a `#tag`, or a `# comment` inside an indented code block are all
content, and a line of spaces is not. The rule is `is_empty_body` in
`_checkpoint_lib.py`, reached from `handoff_frame()` through its
`--has-body` CLI, which answers a body with exit 0: an uncaught exception exits
1 and a library `python3` cannot open exits 2, so a check that crashes or never
ran counts as no body rather than injecting a file on its account. `load-handoff.sh` says what it found on both channels —
`No task frame`, `No todo`, or `No task frame or todo.` — because a loader
that stays silent on an empty frame cannot be told apart from one that never
ran.
2026-09-14 A heading is not a leading `#`,
2026-10-11 TASK.md and TODO.md move to the root

A root `TASK.md` or `TODO.md` that is a symlink is treated as absent by the
loaders, neither read nor counted: the checkpoint refuses one naming the field,
which is where it is reported, and a repository cannot commit a link that has
some other readable file injected as its frame.


### The frame's size

A hook's `additionalContext` longer than 10000 characters is not injected:
Claude Code persists it to a file and the model gets a 2000-character preview in
a `<persisted-output>` block, with nothing saying the rest exists. Measured on
Claude Code 2.1.327: 10000 characters stay inline and 10001 are persisted, counted
in characters (10000 `é` stayed inline), per hook (two hooks of 10000 each both
stayed inline). Both loaders therefore fit the whole string they emit — the
frame, the loader's own notes appended after it and the closing newline — to
`FRAME_LIMIT` in `_checkpoint_lib.py` (10000, counted in UTF-16 code units,
so the cut never depends on the hook's locale). The measurement cannot tell code
points from UTF-16 units, and the host is JavaScript, whose string length counts
UTF-16 units: an emoji, one code point, would be two there, and a code-point
count would then let a frame of emoji through over the limit. A UTF-16 count is
never below the code-point count, so it is safe whichever the host measures. A frame that fits is untouched. Over it, `handoff_frame_fit()`
(`_lib_frame.sh`, through the `--fit-frame` CLI) cuts `TODO.md` at whole
items: an item is a line starting with a list marker at column 0 — `- `, `* `,
`+ `, or an ordered `1. ` or `1) `, since the handoff skill keeps an existing
file's shape — with the lines after it up to its last non-blank line before the
next such line or `##` heading, so a cut leaves the blank line before the next
heading. A line inside a fenced code block (```` ``` ```` or `~~~`) never
starts an item or a section: it extends the item it sits in, so a cut never
splits a fence. A backtick fence's info string holds no backtick, as in
CommonMark, so a line opening on an inline code span opens none. Items go from the end of the file, those under `## Remaining`
and any other section first and those under `## Open decisions` (in any case,
a trailing colon allowed) only when that is not enough; headings stay, and the
header and the task are never cut. The frame then ends with one line saying how
many remaining items and open decisions `TODO.md` holds beyond those shown and
to read it before acting on either list, a zero count omitted and the line
counted in the budget. With every item gone and the budget still exceeded, that
minimal form is emitted anyway. The cut is the smallest run of items, in that
order, that fits; it is found with a binary search and a few renders rather
than one render per dropped item, which is quadratic and took a `TODO.md` of
10000 items past the loaders' 10-second hook timeout.
`/handoff:pending` reads `TODO.md` when it sees that line, and when
the host cut the frame regardless.

## One channel, one writer

Both wrap-up skills decide their content and then make exactly one Bash
call: `handoff-checkpoint`, a PATH-resident shim (`bin/`) over
`scripts/checkpoint.py`, taking the whole wrap-up as a schema-validated
JSON payload on stdin — `skill`, `commit`, the boundary's transition field,
`continue` (a boolean), `rename` at the clear boundary, and `task` / `todo` as a tagged
union: the file's content directly as a string, or an object naming an
action. `task` takes `{"action": "clear"}`; `todo` also takes
`{"action": "keep"}` and `{"action": "edit", "old_string": …,
"new_string": …}`. The task file is authored whole, so it has no edit
action, and no keep — a clear boundary with nothing to carry says so with
`clear`, which is the case an agent used to reach for `null` and get
silence. Both boundaries take `task` and `todo` alike; `rename` is forbidden
by key presence at the compact one. Where a key is taken it is
required by key presence: `null` and an absent key
are each a named error, because a spelling that quietly does the wrong
thing is the defect this shape exists to prevent — a wrong one has to fail
loudly rather than acquire a meaning. The action object holds to the same
rule inside itself: its own `action` is read by key presence, so an explicit
`null` is reported as the value it is rather than as an omission, and any key
the named action does not take is a named error rather than a silent
discard. Ignoring one reopens the defect one level down — an agent told
`must be "clear", got "write"` that corrects only the action leaves its
`content` in place, and the frame is removed with nothing said. The payload's
own key set is closed the same way, a level up: a key outside the union any
skill takes is named rather than discarded, since a *misspelled required* key
already fails by key presence while a *superfluous* one — `tasks` beside a
well-formed `task` and `todo` — did not. That check is flat rather than
per-skill, because every known key under a skill that forbids it is already
rejected upstream by a message naming the skill or the transition, and a
per-skill check has no point to run but ahead of those, where it would
replace their wording with a generic one. What is left for it is a key
belonging to no skill's vocabulary, which has nothing skill-specific to say
about it. A `continue: true` at the clear boundary is refused, naming
`continue`, when neither half would have a body after the plans, before
anything is written; `precompact` is exempt, since a compaction's summary still
carries the conversation. The two
`required` messages name the whole vocabulary for the same reason: that
branch is what an out-of-date producer sending the retired
`{"file_path": …, "content": …}` shape lands on, so it has to say what to
write instead. There is no `file_path` —
`plan_task`/`plan_todo` compose the real path from `HANDOFF_ROOT`, so a
payload-supplied one would ask the agent to derive a path from a root it
cannot read, only to be checked against the one the write uses anyway. A
violation exits non-zero naming the offending field. The wrap-up is applied
whole or not at all: both halves resolve to a plan — the path, the act and the
body — before either file is touched, so every failure the payload and the files can raise leaves the disk
as it was. A failure of the filesystem itself, found while a plan is applied,
is the one thing resolution cannot see: it can follow the first half having
been applied, as two writes in a row always could.
2026-09-07 The payload names its actions,
2026-09-13 Nothing is written until both halves resolve,
2026-09-14 The vocabulary is closed at both levels

It gets its root from `HANDOFF_ROOT`, injected into the command's
environment by a `PreToolUse(Bash)` hook (`inject-checkpoint-root.sh`) that
matches any command containing `handoff-checkpoint` or `handoff-approved`,
resolves the root fresh from the payload `cwd`, and rewrites the command to
`export HANDOFF_ROOT=<quoted>; <original>` via `updatedInput` — `export …;`
rather than a bare `VAR=…` prefix, so the value survives a batched command.
The checkpoint refuses when it is unset or not a directory, naming the
unrecognised-invocation cause. Resolving on every call, at the moment the
value is used, replaces an earlier session-keyed pointer file sampled once at
`SessionStart`: `SessionStart(resume)` fires with the *resuming* process's
cwd, before the harness moves the session into its own project dir, so a
sample taken there could stamp the wrong repo onto a pointer read later in
the same session. See
2026-08-10 The checkpoint takes its root from the command, not a pointer.

The checkpoint applies the writes, composes `.claude/autodrive` from the
transition fields — creating `.claude/` when the project has none, the
sentinel being the one thing left that needs it — through the same sibling
temporary file and rename as a root file, so a link at the sentinel is replaced
rather than written through, and the temporary file's `autodrive.` prefix keeps
an orphan under the `.claude/autodrive*` ignore — and prints on stdout what
the agent does next (see [What the checkpoint
prints](the-checkpoint-directive.md#what-the-checkpoint-prints)). A content
string is written as given, whatever is in it; `{"action": "clear"}` writes the
placeholder, a lone ATX heading (`# No current task` in `TASK.md`, `# Empty
todo list` in `TODO.md`), and the checkpoint removes no root file. The loader
skips the placeholder as it does an absent file, since `is_empty_body` finds no
body in a heading, and a file that stays keeps the next entry an ordinary edit:
a tracked file deleted in the worktree reads to a later agent as someone else's
pending change. An `edit` applies to the placeholder like any content, its
`old_string` the heading line, so the first entry replaces it. `clear` writes
the placeholder when the file is absent too.

What sits at a root name is checked during resolution, under every action,
`keep` included: a symbolic link there is refused, since a write would follow
it to a file the checkpoint does not own, and so is a directory, which no write
can land on. A root file
the call has to read and cannot, unreadable or, for an `edit`, not valid UTF-8,
is refused the same way. Each refusal names the field and exits 2 with nothing
written. A write then lands through a sibling temporary file renamed onto the
root name, which replaces whatever is there, a link included, rather than
writing through it, and keeps the mode of the regular file it replaces. So a link put at the name between resolution
and the write is replaced, not followed. The bound is the last component: a
root reached through a symlinked directory is written where that directory
lies.
2026-10-13 Root files are not followed through symlinks

It **changes no git state** — it queries git read-only and stops there: it
runs in the agent's sandboxed Bash, where `git add` can leave
`.git/index.lock` behind and fail the *next* command (which in the routine
wrap-up is the user's `/commit`). Nothing else stages on its behalf. Under
`with-commit` the commit act the checkpoint prints names the two files, so git
records what the call did to them once the files are added; under
`without-commit` nothing is printed and the files are left modified in the tree
like any edited file.

## The task is bounded

A `task` content string is rejected, before anything is written, when its
body runs over 1000 characters or when any line opens a list item (FR13). The
body is the content without its heading lines, stripped, counted in
characters. A list item is a line opening with `-`, `*`, `+` or a numbered
marker, then whitespace. One error carries whichever facts hold — the line
and its first words, the count against the limit — and then where the
overflow goes: remaining steps and open decisions to `todo`, finished work
cut to one sentence, standing rules and conventions to memory.

The rule exists because the task file had stopped being a pointer. Measured
over the versions written across nineteen repositories, one character in five
described the task in hand; the rest was a plan, a done-log, or working
conventions, each of which has a home. The list rule is the cap's complement:
a short task file that carries its steps as bullets is a todo list in the
wrong file, and no length catches it.
[The argument](decisions.md), 2026-10-11 TASK.md and TODO.md move to the root

## The todo entries are bounded

A call is rejected, before anything is written, when a top-level item of the
`TODO.md` it leaves behind runs over 800 characters (FR14). An item is as
`_todo_items` delimits it (open-decision items included), the boundary the
frame's cutting uses, so the item the cap measures is the one a cut drops. An
item ends at the next list marker at column 0 or the next `##` heading; a `#`
or `###` heading does not end it. Text
after an item that is not an item of its own, a `###` section, a comment, a
code fence or a paragraph, runs into the item above it and counts toward it:
`TODO.md` holds open items only, so such text is detail, and the error's
remedy, moving it into a `plans/` file, is its fix. A measure that stopped
short of it would need Markdown block rules of its own and would let a cut
drop more than it measured. The measure collapses every whitespace run to one
space and strips the ends. The check runs on the body
the todo half has after the call, beside `plan_todo`: `write` its content,
`edit` the edited body, `keep` the file on disk (nothing when absent), `clear`
nothing (its placeholder has no item). It is strict: an oversized item a `keep` or an
`edit` leaves standing blocks the call, which also catches a direct edit of the
file at the next checkpoint, since no hook watches it.

One error, under `todo`, names every item over the cap by the line of its
marker in the `TODO.md` the call would leave and its opening words (marker stripped, cut at a word
boundary to 40 characters), with its length and the limit. It then gives the
remedy in order of preference: move the entry's detail whole into a new
`plans/` file and leave the entry as a pointer to it; split an entry only when
it holds several items; trim only verbiage, cutting no fact.

Entries grow by accretion: a done-log, evidence restated beside its pointer,
several follow-ups in one entry, resume state. Over every version of `TODO.md`
in 22 checkouts (1,819 entries), the median entry is 246 characters, p90 655,
p95 948, and 7% run over 800; entries over 1,000 have a median of 6 versions against 2.
The port fork carries the same check.

## What is guarded

`write-guard.sh` (`PreToolUse(Write|Edit)`) denies a direct write to the
`autodrive` sentinel and to nothing else. The sentinel's state is content, so
a wrong one is writable, and what it holds is run as commands when the turn
ends. `TASK.md` and `TODO.md` are notes the next session reads, and a direct
edit of either is an ordinary edit.

The guard's negative path is one jq parse and a substring test on the path it
was given. Past that the verdict is never on the path as given. A trailing
slash, a `/.` and an `x/..` detour all normalise onto the sentinel under a
last component that is not its name; a JSON string may hold a newline that a
line-oriented read would cut the path at, which is why both fields are read
NUL-terminated; and resolving follows symlinks, so the sentinel's own
resolved name need not be `autodrive`. Three paths settle it: where the write
lands, where this project's sentinel lands, and the given path normalised
without following links. A write that lands on the sentinel is denied as
checkpoint-only. Anywhere else, a name of `autodrive` at either end is
another project's and is denied as a cross-project write. What the guard does
not catch is the sentinel reached by a path that does not mention its name —
through a symlink called something else, or a case variant on a
case-insensitive filesystem. Judging any one of the three paths alone lets
one of those spellings through, and each is a row in `tests/write-guard.bats`.

The three paths come from `scripts/_guard_paths.py`, a file rather than an
inline `python3 -c`, and the name's trailing whitespace is trimmed in two steps
rather than by one nested expansion. These shapes are there for the plugin
directory's validator, whose rules are not published: it refuses script text
it cannot read statically, naming a launcher or a command path it could not
follow, and which shapes it cannot read is known only from its refusals. For
the same reason `load-compact.sh` closes its message with `msg="$msg."` (the
portal listed `msg+="."` as a command path `.`, while `+=` with other operands
passes) and appends the lock note to the context with an `if` rather than a
`${context:+…}` expansion. These are refusals seen, not a complete list. Only
the portal runs that check, so a change to a hook script's shape is validated
there on a pushed ref.

## The Python half

`checkpoint.py` and `_checkpoint_lib.py` are a 2026-08-10 Python port of what
was `checkpoint.sh` + `_checkpoint-lib.sh` (the walker that was ported with
them is gone: [Driving the transition](driving-the-transition.md)): both did
bash's worst work — structured data, not text streams — and both run once per
boundary, never on a hot path, so the interpreter-startup tax lands where it
is cheapest to pay. The hooks that fire on every tool call stay bash. See
2026-08-10 checkpoint.sh and the watcher move to Python.

The port is five modules. `checkpoint.py` runs the call in order, reads the two
environment values the payload cannot carry (`validate_root` for `HANDOFF_ROOT`,
`require_session_id` for `CLAUDE_CODE_SESSION_ID`), composes the sentinel and
orders the directives; `_checkpoint_payload.py` validates the
payload (FR2) and returns the transition and the two halves' actions, writing
nothing; `_checkpoint_plan.py` resolves each half to a plan and applies
the plans; `_checkpoint_lib.py` holds what the
others import and the emptiness rule's CLI; `_checkpoint_host.py` holds the
`/compact` text of the precompact closing line and the escalation sentence
that follows the commit instruction in the memory directive and the commit act.
