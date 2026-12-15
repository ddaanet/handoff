## Remaining

- Release the port submodule fix (patch tier): the released Codex hook cannot find the frame from inside a submodule. Trigger: my human partner asks for a release.

- Release `ddaanet/skills` (patch; commit 345555d renamed `autodrive-handoff` to `handoff` in the `ddaa-handoff` and `ddaa-passation` descriptions, unreleased), then `ddaanet/plugins`, whose `just release` copies those descriptions into `.claude-plugin/marketplace.json:67` and `:89`. A brief sits in each repo's `inbox/`, uncommitted. Trigger: my human partner asks for a release.

- Run live under agy the closing line after a memory commit, `with-commit`, gitlore from an installed location and a run from the installed plugin, listed as not tested in docs/design/agent-ports.md (the read line and `autoname` ran 2026-12-15). Needs a scratch repo with a dirty `gitlore-memory` submodule and `agy -p` run unsandboxed (the sandbox makes `~/.gemini` read-only). Trigger: my human partner asks for the agy closing-line run.

- `~/.claude/settings.json`'s `enabledPlugins` key still names `autodrive-handoff@ddaanet`: change it to `handoff@ddaanet`. Trigger: my human partner edits it, the sandbox refuses the write.

- `clear` writes a placeholder heading (`# Empty todo list`, `# No current task`), and a later appended entry would sit under it (a review inference at scripts/_checkpoint_plan.py:124, never observed). Probe: `clear` a todo, append an entry, see whether the heading survives. Trigger: a frame or TODO.md seen with a placeholder above an entry, or my human partner asks for the probe.
