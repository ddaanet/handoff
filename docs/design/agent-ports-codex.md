# The Codex port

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
  The lookup runs git with `core.fsmonitor` off and `GIT_NO_LAZY_FETCH=1`,
  each a command the superproject's configuration would otherwise have the
  hook run (the fsmonitor hook; a promisor remote's `uploadpack` on a lazy
  fetch of a missing tree), and with git's repository-local variables
  (`GIT_DIR`, `GIT_WORK_TREE`, ...) dropped, so a launching git hook's cannot
  point it at another repository. The cwd is resolved to its physical path
  first, so a symlinked cwd climbs the directories git sees. From there, or from `cwd` outside a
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
