## Open decisions

- `clear` writes a placeholder heading (`# Empty todo list`, `# No current task`) and a later appended entry would leave it above the real items. Unobserved: a code-review inference (scripts/_checkpoint_plan.py:124). Trigger: a frame or TODO.md seen with a placeholder above an entry.

## Remaining

- Run live agy's read line, `autoname` and closing line, listed as not tested in docs/design/agent-ports.md. Trigger: my human partner verifies the account in a browser (agy answers 'not eligible for Antigravity').

- Flip the `ddaanet/plugins` catalog for the rename, as briefed in /Users/david/code/claude-plugins/inbox/2026-12-09-rename-back-to-handoff.md: the release created a `handoff` entry beside the old `autodrive-handoff`; reverse `renames`, drop the old entry, fix README and CLAUDE.md. Then `~/.claude/settings.json`'s `enabledPlugins` key. Trigger: my human partner's go-ahead to write in that repo.

- Codex port, step 6 of plans/2026-12-05-codex-port.md: write `.agents/plugins/marketplace.json` in `ddaanet/plugins` as drafted in /Users/david/code/claude-plugins/inbox/2026-12-08-codex-catalog.md (no `version`, `url` source with `path: codex-plugin`, `ref: dist`). `codex-plugin/` is on `dist` since v0.26.0. The draft predates the rename back: the entry is `handoff`, its URL `https://github.com/ddaanet/handoff.git`, the install id `handoff@ddaanet`. Once the file exists, Codex users can install only what it lists. Trigger: my human partner approves the file.

- README.md's Codex install section: replace the `<marketplace>` placeholder with `ddaanet/plugins` and `handoff@ddaanet`, and drop "published with the next release". Trigger: the Codex catalog lands in `ddaanet/plugins`.
