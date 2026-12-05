## Open decisions

- Whether the port's `validate_root` (agent-plugin/scripts/checkpoint.py) refuses a root inside a submodule, through `git rev-parse --show-superproject-working-tree`. Today only a parenthetical in the port's two boundary skills keeps TASK.md and TODO.md out of the memory store. Cost: a submodule opened as its own project is refused too.
- Whether the port's `pending` skill always reads `TODO.md` once, instead of having the agent judge whether the copy in context is whole and current. Cost: one small read per call.
- Whether the port skills' frontmatter gets its own recipe, `bash plugin-dev/check-frontmatter.sh agent-plugin`, replacing the frontmatter test in tests/test_port_checkpoint.py, with the `check-code` input narrowed to `agent-plugin/skills/*.py`. Today a prose edit to a port skill reruns the linters, bats and pytest.
- The marketplace repo's name: `claude-plugins` is at odds with it also serving Codex. My human partner floated one marketplace under a vendor-neutral name with "agents" in it. The research (2026-12-05, GitHub code search over both marketplace files) found no dominant catalog name; `agent-plugins` is the established neutral form (8 exact, matches the Agent Plugins spec's title) and `agents-plugins` occurs nowhere. Recommended: `ddaanet/agent-plugins`. Step 6 of plans/2026-12-05-codex-port.md waits on it.
- Whether the Codex port's memory commit, and a `with-commit` commit act, get a writable `.git` under Codex's default `workspace-write` sandbox, which makes the project's `.git` read-only: the user grants an escalation, or the directive says the commit needs one. Evidence: plans/reports/2026-12-05-codex-live-smoke.md, check 4.

## Remaining

- Codex port, step 6 of plans/2026-12-05-codex-port.md: the Codex catalog in the marketplace repo, a brief in its inbox and the file only on my human partner's word. Trigger: the marketplace name decision above.
- `just release` is refused under Claude Code 2.1.336 and later: the toolkit's strict validation of the dist tree fails on the `bin/` warning, which only this repo's `validate-plugin` accepts. Trigger: the next release, or a toolkit release answering claude-plugin-dev/inbox/2026-12-04-brief-strict-validate-bin-warning.md.
- Probe Codex driving in a live TUI: a Stop hook queueing a continuation to its own thread (codex queue --thread), and whether an outside compact or rename shows in the TUI; trigger: the Codex port has landed. Evidence: codex report section 4.
