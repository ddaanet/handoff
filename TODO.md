## Remaining

- Release the port submodule fix (patch tier): the released Codex hook cannot find the frame from inside a submodule. Trigger: my human partner asks for a release.

- Run live under agy the closing line after a memory commit and `with-commit`, listed as not tested in docs/design/agent-ports.md (the read line and `autoname` ran 2026-12-15). Needs a scratch repo with a dirty `gitlore-memory` submodule and `agy -p` run unsandboxed (the sandbox makes `~/.gemini` read-only). Trigger: my human partner asks for the agy memory-seam run.

- `~/.claude/settings.json`'s `enabledPlugins` key still names `autodrive-handoff@ddaanet`: change it to `handoff@ddaanet`. Trigger: my human partner edits it, the sandbox refuses the write.
