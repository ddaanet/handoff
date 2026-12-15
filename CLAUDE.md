# Agent Instructions — handoff plugin

## The plugin and its flow

A boundary skill decides the content and issues one `handoff-checkpoint` Bash
call, the whole wrap-up as a schema-validated JSON payload on stdin.
`scripts/checkpoint.py` writes `TASK.md` and `TODO.md` in the project root,
plain tracked files that nothing stages, and composes the sentinel,
`.claude/autodrive`; it does no git work (NFR1). As the turn ends, the mod
(`hooks/handoff.ts`) records the cwd and session id in `classic.Stop`; in
`turn.complete` or at a prompt in the window, `scripts/drive-take.sh` takes
the sentinel this session owns and prints the plan, data only (`{kind, arg, continue, failFile, message}`),
and the mod maps the kind to its own literal `$.command.run` calls and, when
`continue` is true, submits its one literal prompt with `$.prompt.submit`. The
transition's own
`SessionStart(clear|compact)` loader consumes the `pending` sentinel and
injects the frame; `SessionStart(startup)` injects it into a fresh session.
The loaders start no continuation: the mod submits it. `README.md` has the
user-facing version.

`handoff` is the `/clear` boundary's skill, `precompact` the `/compact` one's,
and `autoname` a rename only: the payload's `skill` field names it and keys
what the checkpoint prints. Both carry `task` (FR13: at most 1000 characters
of prose, no list item; content or `clear`) and `todo` (also `keep` or
`edit`), the same at both boundaries but for the `continue` refusal below.
`clear` (bool) under `handoff`,
`compact` (bool, or a focus directive) under `precompact` and `continue`
(bool) at both are required, with no default. `continue: true` is legal only
when the transition is carried out (`typed` in the code), and under `handoff`
is refused when neither file would have a body; the continuation is the fixed
prompt `CONTINUATION` in the mod, which points at the files and carries
nothing, and the sentinel carries only the `continue` flag. `compact: false`
writes a `prepare` marker that runs nothing (FR-G), on which
`SessionStart(compact)` gates the frame's re-injection.

The sentinel's line 1 is its state, line 2 its kind (`rename`, `clear`,
`compact`, or `prepare`; `clear` and `compact` take a trailing ` continue`)
and line 3 its one argument, a title or a focus: `held <session>`
waits on `bin/handoff-approved`, `armed <session>` on its owner's turn end,
and an ownerless `pending` on the loader. It is held iff (its kind is not `prepare`
∧ a memory directive was emitted) ∨ (driven ∧ `with-commit`). A plan of
`kind: null` or `prepare` carries a message and runs nothing. The checkpoint is the
sentinel's one composer (FR3): past it, `handoff_drive_arm` rewrites the
state line, and `write-guard.sh` denies an agent `Write`/`Edit` to the file.

The checkpoint's stdout is the procedure for the call's cell, which no skill
restates. It includes a directive to the `gitlore:commit` skill when the
`gitlore-memory` submodule is dirty (so the plugin needs a gitlore that ships
that skill) and the commit act under `with-commit`, and ends with the
`handoff-approved` instruction or the closing line. Parts and order:
`docs/design/the-checkpoint-directive.md`. The mod needs Claude Code >= 2.1.287
and does not load under `--safe-mode`, on an older Claude Code or under
managed settings that omit the plugin; the sweep's note says so. The FR and
NFR labels: `docs/design.md#requirements`.

## Components

One line each, with the node under `docs/design/` that holds its behaviour.

- `.claude-plugin/plugin.json` — manifest, with no minimum-version field
- `hooks/hooks.json` — the mod and six command hooks → driving-the-transition.md
- `hooks/handoff.ts` — the mod, which holds the commands and the prompt and
  runs the plan → driving-the-transition.md, the-sentinel.md
- `skills/handoff/SKILL.md` — clear boundary → the-skills.md
- `skills/precompact/SKILL.md` — the compact boundary → the-skills.md
- `skills/autoname/SKILL.md` — a session title → the-skills.md
- `skills/pending/SKILL.md` — lists the frame's open items → the-skills.md
- `skills/handoff/references/design.md` — condensed design notes that ship
  with the skill
- `bin/handoff-checkpoint` — PATH shim that execs `scripts/checkpoint.py`,
  since `${CLAUDE_PLUGIN_ROOT}` is unset in the agent's Bash
- `bin/handoff-approved` — leaves `held` → the-checkpoint-directive.md
- `scripts/checkpoint.py` — the one write path → the-write-path.md,
  the-checkpoint-directive.md
- `scripts/_checkpoint_payload.py` — payload validation → the-write-path.md
- `scripts/_checkpoint_plan.py` — the file plans → the-write-path.md
- `scripts/_checkpoint_lib.py` — `err`, `is_empty_body`, the directive texts
  → the-write-path.md, the-checkpoint-directive.md
- `scripts/_drive_lock.py` — the sentinel's advisory lock → sentinel-lock.md
- `scripts/_guard_paths.py` — the paths `write-guard.sh` judges → the-write-path.md
- `scripts/worktree_root.py` — the session-root resolver → scoping.md
- `scripts/_lib.sh` — the one sourced helper: constants, root resolver, lock,
  owner liveness; sources the next three → scoping.md,
  sessions-sharing-a-root.md
- `scripts/_lib_frame.sh` — `handoff_frame` → the-write-path.md
- `scripts/_lib_drive.sh` — the sentinel's grammar → the-sentinel.md
- `scripts/_lib_files.sh` — no-follow reads, replacing writes → scoping.md
- `scripts/drive-take.sh` — takes this session's `armed` sentinel, prints the
  plan → driving-the-transition.md
- `scripts/load-handoff.sh` — `SessionStart(startup|clear)` loader →
  driving-the-transition.md
- `scripts/load-compact.sh` — `SessionStart(compact)` loader →
  driving-the-transition.md
- `scripts/drive-cancel.sh` — the mod's `prompt.submit` cancel of the clear
  or compact its window's take left `pending` → queued-prompts.md
- `scripts/report-drive-failure.sh` — `UserPromptSubmit`: failure report,
  sweep, drift note → driving-the-transition.md, queued-prompts.md,
  sessions-sharing-a-root.md
- `release.manifests` — the further manifests a release bumps →
  release-infrastructure.md
- `scripts/check-versions.sh` — the three manifests' version coupling →
  release-infrastructure.md
- `scripts/write-guard.sh` — `PreToolUse(Write|Edit)`: denies a direct write
  to the sentinel → the-write-path.md
- `scripts/inject-checkpoint-root.sh` — `PreToolUse(Bash)`: exports
  `HANDOFF_ROOT`, records the prompt marker → scoping.md
- `scripts/session-pointer.sh` — sweeps stale markers → scoping.md
- `tests/gen_mod_fixtures.py` — renders `tests/mod/fixtures.ts` from
  `tests/mod/fixtures/*.json`
- `plugin-dev/` — vendored toolkit, read-only → release-infrastructure.md
- `agent-plugin/` — the Vibe and agy port: skills with the forked write path in
  `scripts/` and copies in the caller skills (`just sync-checkpoint`) →
  agent-ports.md
- `codex-plugin/` — the Codex port: manifest, hook config and the Codex host
  module committed; its skills and `hooks/_checkpoint_lib.py` generated by
  `just build`, gitignored → agent-ports-codex.md
- `codex-plugin/hooks/load_frame.py` — the SessionStart hook that injects the
  frame, finding the root above a subdirectory session → agent-ports-codex.md
- `scripts/build_codex.py` — generates the Codex tree's skills and hook library
  from committed files → agent-ports-codex.md
- `.envrc` — activates the venv and pulls in `~/code/.envrc`
- `.claude/rules/` — editing conventions, each scoped by its `paths:`

## Routing

What you are touching → what to read first, under `docs/design/`:

- `checkpoint.py`, `_checkpoint_payload.py`, `_checkpoint_plan.py`,
  `_checkpoint_lib.py`, `write-guard.sh`, `handoff_frame`,
  the two files, FR1–FR8, FR13, FR14, NFR1–NFR3 → `the-write-path.md`
- any `skills/*/SKILL.md`, a `skill` value, the `clear`/`compact`/`continue`/
  `commit` fields → `the-skills.md`
- `hooks/handoff.ts`, `drive-take.sh`, `load-handoff.sh`, `load-compact.sh`,
  `report-drive-failure.sh`'s sweep, FR-G → `driving-the-transition.md`;
  `.claude/autodrive`, its kinds, states and grammar, `handoff_drive_read`,
  `DRIVE_KIND`/`DRIVE_ARG`/`DRIVE_CONTINUE` → `the-sentinel.md`; a prompt arriving while the arming turn runs or
  after its `Stop`, the prompt marker, `drive-cancel.sh` → `queued-prompts.md`; the sentinel's lock,
  `_drive_lock.py`, `handoff_lock_take` → `sentinel-lock.md`; a second session
  in the root, `handoff_owner_live`, `HANDOFF_OWNER_LIVE_SECS`,
  `autodrive.swept`, the sweep's `foreign` state → `sessions-sharing-a-root.md`
- `handoff-approved`, `closing_directive`, `ledger_path`, `held`,
  `with-commit`, the gitlore seam, FR9, FR12 → `the-checkpoint-directive.md`
- `worktree_root.py`, `handoff_root_read`, `inject-checkpoint-root.sh`,
  `session-pointer.sh`, `HANDOFF_ROOT` → `scoping.md`
- `agent-plugin/`, its schema fork, the pasted `/compact` direction, the
  AGENTS.md loader line, `sync-checkpoint` → `agent-ports.md`;
  `codex-plugin/`, `build_codex.py` → `agent-ports-codex.md`
- `plugin-dev/`, `release.just`, `$MARKETPLACE_DIR`, `check-versions.sh` →
  `release-infrastructure.md`
- weighing or adding a standing call → `decisions.md`; re-proposing something
  ruled out → `rejected-alternatives.md`

## Where documents go

- `docs/design.md` — the design hub; `docs/design/` — one node per
  mechanism, read before making a claim about it.
- `plans/` — specs, proposals, implementation plans and their reports.
- `inbox/` — what arrives from a session in another repository.
- Design history is `git log`; the records up to 2026-10-31 are in the
  `changelog-archive` tag's `docs/changelog/`.
- The editing rules for the three directories: `.claude/rules/docs.md`.

## Conventions

- `TASK.md` and `TODO.md` live in the project root (FR4), plain tracked
  files that no hook guards or stages. Changing either's path or shape is a
  breaking change and requires a version bump.
- `TODO.md` holds **open items only**. A finished item is dropped, never
  checked off: what landed is reconstructable from `git log`, and a done item
  still listed reads as outstanding and gets redone.
- `plugin-dev/` is vendored and read-only.
- When acknowledging a release request — an `X.Y.Z` version or a tier; the
  release itself always runs as `just release <tier>` — name both push targets up
  front — "bumps `handoff` (tag + GH release) and `plugins`
  (marketplace entry)" — since auto-mode's permission harness reads only the
  current message.
- `version-guard.sh` (wired in `.claude/settings.json`) refuses agent edits
  that change `plugin.json`'s `.version`; `check-versions` in the gate
  couples the Claude, Vibe and Codex manifests (`.claude-plugin/plugin.json`,
  `agent-plugin/plugin.json`, `codex-plugin/.codex-plugin/plugin.json`), and
  `release` bumps the last two through
  `release.manifests` (`docs/design/release-infrastructure.md`).
- A design change rewrites the design prose it invalidates, in the same
  commit; the commit body says why it changed.

## Gates

The shell hooks are tested with bats, the Python with pytest, the mod with
`claude plugin test` (`tests/mod/*.test.ts` against `tests/mod/rig.ts`).
pytest runs off a uv-managed venv that direnv activates (`.envrc` exports
`VIRTUAL_ENV` and prepends its `bin` to `PATH`), so the recipes call bare
`pytest`, never `uv run`; `uv sync` materializes it (`uv.lock` is committed,
`.venv/` gitignored). `claude` is excluded from the command sandbox: every
`claude` call from the agent's Bash, and so `just precommit`,
`just validate-plugin` and `just mod-smoke`, needs `dangerouslyDisableSandbox`.

- `just precommit` — the gate, run before every commit; needs the venv. It
  depends on `check-plugin`, `check-code` and `check-frontmatter-port`, cached
  gates that skip while their inputs are unchanged (`PLUGIN_DEV_GATE_FORCE=1`
  runs them regardless); `check-frontmatter-port` runs the frontmatter script on
  `agent-plugin`, which the root `check-frontmatter` never reads, and caches on
  the port skills' `SKILL.md` files and that script. It depends also on
  `check-refs`, `check-size`, `check-frontmatter`, `check-modes` and
  `check-versions` (the three manifests' coupling),
  uncached checks that run every time: Markdown links, the toolkit's byte caps
  (20000, 10000 for a `SKILL.md`), that each `SKILL.md`'s frontmatter is YAML
  that obeys the toolkit's field rules (it reads PyYAML through the venv's
  `python3`), and that every `#!` file under `plugin-dev/` is executable.
  A file kept over a cap is listed in the root `size.exempt`, with what ends
  its overage. `release` depends on `precommit` through `prerelease`.
- The `justfile` lists each gate's inputs: a new component directory the
  plugin validator reads (`agents/`, `commands/`) goes into `check-plugin`'s.
- `just validate-plugin` — `claude plugin validate --strict --json`, failing
  on any error or warning except three that cannot be fixed: the root
  `CLAUDE.md` "not loaded as project context" warning, the "claude.ai refuses"
  warning for `bin/`, and the invalid-JSON error for an empty root `.mcp.json`
  the command sandbox creates.
- `just mod-smoke` — a live `claude -p` smoke test, deselected from
  `precommit`; run it when the mod, a loader or the sentinel's shape changes.
- `just hook-test` — `bats tests/*.bats` alone; `just py-test` — `pytest`.
- `just release` needs `MARKETPLACE_DIR`, which `~/code/.envrc` exports and
  this repo's `.envrc` pulls in with `source_up_if_exists`; `direnv allow`
  once per clone. See `docs/design/release-infrastructure.md`.

## Non-goals and the frame

- The frame is a timestamp header plus the inlined `TASK.md` and `TODO.md`,
  with no transcript, session id or file list:
  `docs/design/the-write-path.md#the-seam`.
- Non-goals: `docs/design.md#non-goals`. The one that changes what an agent
  does: concurrent sessions in one root are unsupported, so one session per
  root, or a worktree each.

## What this file holds

These are the conventions for editing the plugin's skill, hook, mod or script
inside this repo. Every session here loads this file, so it holds only what
is needed before any file is opened: the flow, one line per component, the
routing, the always-on conventions and the gates; no mechanism prose, no test
inventory. A behaviour goes in its design node, a test's coverage in the test
file, an editing convention in the `.claude/rules/` file whose `paths:` cover
the files it governs, and a new component adds one line to the index.

@memory/ddaanet/shared-claude.md
