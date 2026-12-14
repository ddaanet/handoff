## Open decisions

- `clear` writes a placeholder heading (`# Empty todo list`, `# No current task`) and a later appended entry would leave it above the real items. Unobserved: a code-review inference (scripts/_checkpoint_plan.py:124). Trigger: a frame or TODO.md seen with a placeholder above an entry.

## Remaining

- Release the port submodule fix (patch tier): the released Codex hook cannot find the frame from inside a submodule. Trigger: my human partner asks for a release.

- Run live agy's read line, `autoname` and closing line, listed as not tested in docs/design/agent-ports.md. Trigger: my human partner verifies the account in a browser (agy answers 'not eligible for Antigravity').

- `ddaa-handoff` and `ddaa-passation` in the `ddaanet/plugins` catalog still describe the plugin as `autodrive-handoff`; the text comes from `plugin.json` in `ddaanet/skills`. Trigger: my human partner's go-ahead to write a note in that repo.

- `~/.claude/settings.json`'s `enabledPlugins` key still names `autodrive-handoff@ddaanet`: change it to `handoff@ddaanet`. Trigger: my human partner edits it, the sandbox refuses the write.

- The `handoff` section of `ddaanet/plugins`' README.md says only `TODO.md` is written before a `/compact`; both files are. Trigger: my human partner's go-ahead to write in that repo again.
