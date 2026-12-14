# The agent ports

The ports of the plugin to Mistral Vibe and agy (Google Antigravity CLI), one
tree, `agent-plugin/`, and to OpenAI Codex CLI, a second tree,
`codex-plugin/`, and what could not cross. The Vibe and agy port is
mechanism-shaped by the portability findings
(`memory/vibe-plugin-portability.md`, verified against mistral-vibe 3.0.1, and
the agy platform findings, `plans/reports/2026-12-01-agy-platform-findings.md`):
neither host has a SessionStart hook that runs at the moments the frame is needed. The mod cannot
run in any form: Vibe's Claude-format adapter refuses executable scripts, and
agy has no module surface. The tree is a separate one: four skills, one write
path, and one frame carrier, a read line in the consumer's AGENTS.md, for both hosts.
Neither host can execute a prompt or drive a transition: `/clear`, `/compact`
and a continuation cannot be typed by the plugin, so the mechanics are the
simple ones. Codex has a SessionStart hook and so loads the frame as Claude
does, but no transition is driven there either; its section is last.

## What both hosts share

The write path ports; everything that ordered a transition around it drops.
The consequences, kept together so the shape reads in one place:

- **The write path is `agent-plugin/scripts/checkpoint.py`** and its three
  `_checkpoint_*` siblings. The payload schema loses `continue`, `clear` and
  `compact`: it carries no transition flag, because nothing drives a
  transition and the closing line is the same either way; each key is refused
  as unknown. `precompact` drives no compaction: it is the memory flush and
  the `TASK.md`/`TODO.md` update, then the closing line handing the user a
  `/compact` line to paste.
- **The transition is user-run.** Nothing here can type `/clear`
  (`/compact`, `/rename`), so the closing directive names the command for the
  user instead of announcing an armed transition, and the skills' anti-pattern
  "never print the command for the user to run" inverts into its instruction.
  The skill bodies carry the inversion; the checkpoint names the commands only
  in the closing line and the rename part (autoname's: the decided title, a
  line saying nothing here can type `/rename`, then the command). Under
  `handoff` the title rides the closing line itself, `/clear` then
  `/rename <title>` in the order typed, because `/rename` titles the current
  session and a part printed above the `/clear` would be typed first.
- **The frame reaches the fresh session through the project's AGENTS.md**,
  which replaces the SessionStart loaders; both hosts read it and neither
  reads CLAUDE.md. The carrier is the same on both, a read line (the Vibe
  section), with no `persisted-output` wrapper. The line ships in
  `agent-plugin/README.md` for consumer projects; this repo's own `AGENTS.md`
  is the ddaanet-flavoured instance (the frame files plus the memory
  entry-points, directed 2026-11-23). The `pending` skill always reads
  `TODO.md` once: a copy in context can be cut or stale, and the agent cannot
  tell it from a whole one. The file is the nearest `TODO.md` at or
  above the cwd, not past the git toplevel (the cwd's only outside a
  repository); finding none, it names where the search stopped. Inside a
  submodule the search, like the read line, starts outside it, at the mount
  point's directory, where the checkpoint can write.
- **No sentinel, no lock, no hold, no `handoff-approved`, no write guard.**
  Each dropped piece lacked its carrier for a structural reason, not because
  hooks are out of scope: Vibe's `pre_tool`/`post_tool` hooks, which run from
  a project's or user's `.vibe/hooks.toml`, and agy's PreToolUse and Stop are
  real surface, in scope where a particular need is — [the decisions
  ledger](decisions.md) documents why a version guard is not one.
  There is no competing take to lock against and nothing to arm; a call's
  root is the cwd, guarded by a run-from-the-project-root check inside the
  checkpoint. The check also refuses a cwd inside a git submodule, found by
  `git rev-parse --show-superproject-working-tree`, so the files never land in
  the memory store, at the cost of refusing a submodule opened as its own
  project; the read line, `pending` and the Codex hook go to the superproject
  to match. A direct edit to `TASK.md`/`TODO.md` is a plain file write, as
  under Claude those files always were (NFR1). The hold has nothing to guard:
  under Claude it keeps commands that fire at the turn's end from running over
  a pending memory approval, and here the port runs nothing at the turn's end.
  What is left is the order the user is shown things, and the printed order
  settles it: the memory directive first, the commit act and the closing line
  after it, each opening "Once everything above is done". `gitlore:commit`
  ends its turn on the summary, so the `/clear` or `/compact` line reaches
  the user only in the reply after the approval, once the memory commit (and
  any commit the ask implies) is made.
- **Memory rides gitlore.** The memory directive is the Claude text, sending
  the agent to `gitlore:commit`, followed by the host's escalation sentence
  (`COMMIT_ESCALATION` in `_checkpoint_host.py`), which also follows the commit
  act's first sentence; the shared value is empty, and only Codex sets one. Step 1 of the two boundary skills differs
  from Claude's, which writes auto-memory directly: it writes durable facts
  through `gitlore:memory-writing`, is the only work before the checkpoint
  bar that of a release the request runs, and commits no memory. Under with-commit the commit act names the memory
  gitlink `gitlore:commit` staged, so the parent commit carries the pointer. A
  mounted `gitlore-memory` submodule is taken to mean the repo uses gitlore:
  the checkpoint does not detect an install without it. How
  gitlore's helper commands are reached is gitlore's own: its skills run them
  by path where the bare name does not resolve.

## Where the copies live

The canonical Python is `agent-plugin/scripts/`; `just sync-checkpoint` copies the
five modules into the three caller skills (`handoff`, `precompact`,
`autoname`; `autoname` runs from any directory, with no project root
required), and each skill invokes the copy through the base directory: the
directory holding the SKILL.md just loaded, which some hosts print as
`Base directory for this skill: <path>`. The copies are not a build artifact a
host assembles: the installed plugin ships them as-is, so byte equality is
what keeps the copies one program, and it is asserted by
`tests/test_port_checkpoint.py`. The fork is not type-checked: mypy and ty read
only `scripts/` and `tests/` (`[tool.mypy] files`, `[tool.ty]` in
`pyproject.toml`), and three directories of flat modules reusing the same
names would collide under them. What covers it is ruff, docformatter and
`tests/test_port_checkpoint.py`, whose byte-equality assertion ties the
copies to the canonical modules. The check-size caps apply to every file as
usual; the checkpoint fork's directory is sized like the Claude one.

## The compact seam

There is no way to drive a compaction on either host, so `precompact` does
what `handoff` does to the two files and ends on a `/compact <direction>` line
for the user to paste: both files survive the compaction on disk. Vibe's TUI
`/compact` takes optional text to guide the summary (3.0.1,
`/compact [instructions]`), appended to the builtin summary request; agy
takes the same argument. The direction (`COMPACT_DIRECTION` in
`_checkpoint_host.py`, the module that holds the closing line's `/compact`
text and the escalation sentence, and the one a host that differs in either
overrides) says the two
files are the task frame and must not be reproduced, asks the summary for the
current task and next action as the conversation stands, and says the next
turn first reads both files from disk.
No focus field exists: a user who wants one adds it to the pasted line.

The read line fires only at a session's first prompt, so a compaction not run
through the pasted line (a bare `/compact`, the host's automatic compaction)
leaves nothing to re-read the files; the user asks the agent to, or runs
`precompact` first. This changes from agy's includes, which survived any
compaction.

This replaced an installed `compaction_prompt_id` prompt under Vibe. Plugins
cannot execute a prompt, and that prompt replaced the whole builtin summary
request, had to be installed and refreshed by hand, and broke config
validation when its file was missing. A direction on the user's own
`/compact` has none of those costs.

## Mistral Vibe

- **Frame carrier: a read line.** A plugin's hooks are parsed but never run,
  and Vibe's hook surface is `post_agent`/`pre_tool`/`post_tool` only, with no
  SessionStart, Stop or PreCompact. So one AGENTS.md line tells the agent to
  read both files before the first prompt. Vibe splices AGENTS.md verbatim. A
  headless run in an untrusted folder ignores AGENTS.md, so the line is skipped
  without a word.
- **Install** is copy-plus-one-config-step, in `agent-plugin/README.md`; the
  skills register as `handoff:<name>`.
- **gitlore installs natively** (from 0.14.0, at `~/.vibe/plugins/gitlore`, a
  native Vibe plugin whose `plugin.json` carries the
  `extensions."ai.mistral.vibe"` block), so `gitlore:memory-writing` and
  `gitlore:commit` exist under those names, `{plugin namespace}:{frontmatter
  name}` (`_native.py`, verified in the 3.0.1 source).
- **Verification.** Source and tests, 2026-11-23, 3.0.1: the end-to-end
  checkpoint (payload on stdin from a skill-directory path), the schema fork,
  and gitlore's alias naming. The read line passed live, 2026-12-09, 3.0.1,
  headless `vibe --trust -p` with stdin closed (open, it hangs). Live,
  2026-11-28, 3.0.1, headless `vibe --trust
  -p` in a clone of this repo, a fresh copy of `agent-plugin/` under a
  separate `VIBE_HOME`: `/handoff:handoff` resolved under that
  slash-menu spelling, the skill ran `checkpoint.py` from its own directory,
  the dirty `gitlore-memory` submodule drew the memory directive, and the
  agent loaded `gitlore:commit`, showed a summary and stopped for approval. A
  symlink of the Claude cache into `~/.vibe/plugins/` was probed live on
  2026-11-23 (all six `gitlore:*` skills surfaced under exact names) and then
  removed as ruled out. gitlore 0.14.0's native install was checked on
  2026-11-28 by its tree alone: manifest name `gitlore`, and `commit` and
  `memory-writing` as the two skills' frontmatter names; the 2026-11-28 probe
  above reached `gitlore:commit` through the boundary.

## agy

- **Frame carrier: the read line**, the Vibe one, in the project's
  `AGENTS.md`: the agent reads both files at the session's first prompt. agy's
  `@[Task frame](TASK.md)` and `@[Todo list](TODO.md)` includes are not used.
  They expand into the system prompt and reflect an on-disk edit on the next
  turn (live, 2026-12-02), and `TASK.md` and `TODO.md` are edited mid-session,
  items appended or dropped; by prefix caching an edit to the system prompt
  would void the prompt cache of the whole conversation on the next request.
  That invalidation is inferred, not measured. A read is a tool result in
  history, which a later edit does not touch. After `/clear` the line applies
  again; after `/compact` the pasted direction already tells the next turn to
  read both files.
- **Why neither an include nor a hook.** An include costs the cache, above.
  agy's SessionStart hook did not fire on `/compact`, and whether it fires on
  `/clear` is unrecorded, so a hook would drop the frame at every compaction
  and may at every clear.
- **Why nothing drives a transition.** A `/compact` injected by a hook arrives
  as literal text, and no way to submit a prompt into the running TUI was
  found.
- **Install** is `agy plugin install ./agent-plugin`; the same command is the
  update. The skills register as `handoff:<name>`.
- **gitlore.** Its skills register under agy under their exact names, and
  `gitlore:commit` is the only one that was run there. `gitlore:resolve`
  dispatches gitlore's `memory-merger` agent, which `agy plugin validate` says
  the loader skips. The `gitlore-commit` helper is not on PATH, and the skill
  runs it by path from the gitlore plugin's `bin/`. The memory commit may need
  to run outside agy's terminal sandbox, where `.git` was read-only in the live
  test.
- **Verification, live, 2026-12-02**, interactive agy 1.5.21 (Linux), a scratch
  repo with the tree copied to `.agents/plugins/handoff/`: both
  includes in the rules at startup, current after an on-disk edit and after an
  interactive `/clear` (the includes are no longer used, above); `handoff:handoff` read `SKILL.md` by absolute
  path, ran `checkpoint.py` from that directory and ended on the `/clear` then
  `/rename <title>` line, which titled the fresh conversation when typed;
  `handoff:precompact`'s `/compact <direction>` line, pasted,
  compacted the conversation and agy answered from the two files on disk;
  `handoff:pending` listed the right items. In an isolated HOME, `agy
  plugin install ./agent-plugin` installed 4 skills to
  `~/.gemini/config/plugins/handoff`, and a second run replaced the
  installation and dropped stale files. Live, 2026-12-01: the absent-include
  literal, a 5.7 KB include inlined whole, and SessionStart not firing on
  `/compact`. Docs only, and limits of the includes no longer used: the
  24,000-byte and 20,000-token limits.
- **Verification of the memory seam, live, 2026-12-02**, headless `agy -p`
  1.5.21 over three turns, gitlore 0.16.1 as a workspace copy and no gitlore
  directory on PATH: the dirty `gitlore-memory` submodule drew the memory
  directive, the agent loaded `gitlore:commit`, showed its summary and stopped
  for approval; once approved, the commit landed by the path form, outside the
  sandbox, and the gitlink was staged.
- **Not tested:** the read line live under agy; `autoname` live under agy; the closing line after a memory
  commit, and with-commit, under agy; gitlore from an installed location; a live run from the installed location (the live run used the
  workspace copy). Detail: `plans/reports/2026-12-01-agy-platform-findings.md`.

## Codex

The tree `codex-plugin/` ships the same four skills and write path as the
other ports and carries the frame the way Claude does, by a hook, since Codex
has a SessionStart hook that fires when the frame is needed. Platform facts:
`plans/reports/2026-12-01-codex-platform-findings.md` (codex-cli 0.163.0); the
decisions: `plans/2026-12-05-codex-port.md`.

- **Frame carrier: a SessionStart hook.** `hooks/hooks.json` has one group,
  matcher `startup|clear|compact`, running `hooks/load_frame.py`. A start or a
  clear fires at the first turn of the session, a compaction's `compact` at the
  start of the next turn. The hook prints `additionalContext`: the Claude
  loader's frame (`handoff_frame`), a timestamp header and each of `TASK.md`
  and `TODO.md` that has a body by `is_empty_body`, a missing half named
  after it, and nothing when neither has one. A symlink is absent, never read.
  There is no fitting: over the host's 2500-token cap per context, Codex shows
  a head and tail preview and the path of the full text, which the agent can
  read; that cost is accepted.
- **The root is found, not taken from the payload.** The payload's `cwd` is
  the session's, which can be a subdirectory, while the checkpoint writes in
  the project root the skill `cd`s to. `load_frame.py` first leaves any git
  submodule for the directory holding its toplevel, until outside every one,
  since the checkpoint writes inside none: a submodule's own `TASK.md` or
  `TODO.md` does not shadow the superproject's, and a frame in the
  superproject between its toplevel and the mount point is still the nearest.
  The lookup runs git with `core.fsmonitor` off, a command the repository
  would otherwise have the hook run. From there, or from `cwd` outside a
  submodule or when git fails, it walks up to the nearest directory holding a regular `TASK.md` or
  `TODO.md`, and never past the git root: the nearest directory holding a
  `.git` the current user owns, one owned by another user being skipped. With
  no git root only `cwd` is considered. The directory settled on must be the
  user's, else the hook prints nothing. The bound keeps a file planted by
  another user in a shared directory such as `/tmp` out of the agent's
  context; the two files' own ownership is not checked.
- **Install** is `codex plugin marketplace add <source>` then `codex plugin
  add handoff@<marketplace>`, published as `handoff@ddaanet` from
  `ddaanet/plugins`; Codex takes the first marketplace file
  found, `.agents/plugins/marketplace.json` before
  `.claude-plugin/marketplace.json` (`core-plugins/src/marketplace.rs:20-24`,
  read at `rust-v0.163.0`).
  The Claude tree installs on Codex, skills and all, but its `hooks.json`
  fails to parse (the mod's `modules` key) and no hook loads, which is why a
  tree of its own exists. Its manifest is `.codex-plugin/plugin.json`, with no
  root `plugin.json`: Codex drops every hook of a plugin whose root
  `plugin.json` carries the Agent Plugins `$schema`, and reads that root
  manifest before `.codex-plugin/` (`core-plugins/src/loader.rs:966-976`, per
  `plans/2026-12-01-codex-agy-ports.md`).
- **Skills** register as `handoff:<name>` and have no
  slash spelling: the user types `$handoff:handoff`, or names the
  skill in plain text.
- **A plugin hook runs only once reviewed.** Until the user approves it in
  `/hooks`, Codex lists it as untrusted and the frame does not load; an edit to
  the hook, such as an update, makes it untrusted again. The README says so.
- **The closing line is a bare `/compact`.** Codex's `/compact` takes no
  argument. The direction exists to steer the compactor, and the pointer to the
  two files only compensates for a host with no SessionStart injection, which
  Codex has, so `precompact` ends on `/compact` alone. The transitions stay
  user-run, as under the other ports, though a Stop hook's `codex queue` and an
  outside rename or compact do reach a running TUI (the 2026-12-14 report).
- **The commits ask for escalation.** Codex's `workspace-write` sandbox mounts
  the project's `.git` read-only, so the memory commit and the `with-commit`
  commit fail sandboxed, and the agent asks to escalate only when told to.
  The memory directive ends on, and the commit act's first sentence is followed
  by, "The commit writes the project .git, which your sandbox mounts
  read-only, so run it with escalated permissions." Live, the agent asked for
  escalation before its first attempt in 3 runs of 3 for the memory commit and
  3 of 3 for the commit act. Evidence:
  `plans/reports/2026-12-05-codex-live-smoke.md`, checks 4b and 4c, and
  `plans/reports/2026-12-14-codex-live-probes.md`.
- **The build.** The committed `codex-plugin/` holds the manifest, the hook and
  its config, and `_checkpoint_host.py`, the Codex value of the host seam.
  `just build` runs `scripts/build_codex.py`, which writes the rest from
  committed files: `skills/<name>/` for the four skills of `agent-plugin/skills/`
  (the checkpoint skills with the modules of `agent-plugin/scripts/`, the host
  module being the Codex one: the bare `/compact` and the escalation sentence) and `hooks/_checkpoint_lib.py`, the library
  `load_frame.py` imports. Those are gitignored, so the skills are generated
  rather than a third copy to keep in step. `dist.include` lists
  `codex-plugin`, so the dist build, which runs `build` in a scratch copy,
  ships the generated files. The host module is a file the build swaps rather
  than a runtime check of the host.
