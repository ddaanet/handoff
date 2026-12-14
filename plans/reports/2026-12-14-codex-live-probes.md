# Codex live probes: driving a running TUI, and the commit act

2026-12-14, `codex-cli 0.163.0`, model `gpt-6.1-terra`. An isolated
`CODEX_HOME` under `/tmp` holding a copy of `auth.json`, hooks trusted by
their hashes, scratch repositories, and the TUI in a private tmux server, run
outside the Claude Code sandbox. The home and repositories were deleted
afterwards.

## Driving a running TUI

The TUI ran on the shared app-server daemon.

- **Stop hook queueing a continuation: works.** A user-level Stop hook ran
  `codex queue --thread <session_id> --message …` once. The TUI ran the queued
  message as the next turn with no keypress.
- **Outside rename: shows.** `thread/name/set`, sent by a second client
  through `codex app-server proxy` (WebSocket framing over the pipe), changed
  the name in the TUI's footer and `/status`.
- **Outside compact: shows.** `thread/compact/start` from the same client
  printed "Context compacted" in the TUI.

Not probed: a plugin hook (rather than a user-level one) doing the queueing,
and a rename or compact requested from inside the Stop hook.

## The `with-commit` commit act

The released `dist` tree (0.26.0) installed from a local marketplace; three
fresh repositories with one uncommitted change, no memory store; one turn,
`$handoff:handoff and commit the change to greet.py`, at the TUI's default
permissions ("Workspace (Ask for approval)").

3 runs of 3 asked for approval to run `git add … && git commit …` outside the
sandbox before any sandboxed attempt, and each commit landed once approved.
The user message said nothing about the sandbox or escalation. No run without
the escalation sentence was made, so this shows the released text works, not
that the sentence is what made the difference.
