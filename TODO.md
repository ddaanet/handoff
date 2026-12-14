## Remaining

- Release the port submodule fix (patch tier): the released Codex hook cannot find the frame from inside a submodule. Trigger: my human partner asks for a release.

- Run live agy's read line, `autoname` and closing line, listed as not tested in docs/design/agent-ports.md. Trigger: my human partner verifies the account in a browser (agy answers 'not eligible for Antigravity').

- `~/.claude/settings.json`'s `enabledPlugins` key still names `autodrive-handoff@ddaanet`: change it to `handoff@ddaanet`. Trigger: my human partner edits it, the sandbox refuses the write.
