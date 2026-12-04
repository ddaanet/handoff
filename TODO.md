## Open decisions

- Whether the port's `validate_root` (agent-plugin/scripts/checkpoint.py) refuses a root inside a submodule, through `git rev-parse --show-superproject-working-tree`. Today only a parenthetical in the port's two boundary skills keeps TASK.md and TODO.md out of the memory store. Cost: a submodule opened as its own project is refused too.
- Whether the port's `pending` skill always reads `TODO.md` once, instead of having the agent judge whether the copy in context is whole and current. Cost: one small read per call.
- Whether the port skills' frontmatter gets its own recipe, `bash plugin-dev/check-frontmatter.sh agent-plugin`, replacing the frontmatter test in tests/test_port_checkpoint.py, with the `check-code` input narrowed to `agent-plugin/skills/*.py`. Today a prose edit to a port skill reruns the linters, bats and pytest.

## Remaining

- Build the Codex port (native tree, SessionStart frame hook, Codex marketplace file in claude-plugins) with the dist build step of toolkit 0.19.0, vendored here; inbox/2026-12-03-dist-build-step-shipped.md says how to adopt it. Its live check includes gitlore:commit through the by-path helper fallback, seen working under agy only.
- Probe Codex driving in a live TUI: a Stop hook queueing a continuation to its own thread (codex queue --thread), and whether an outside compact or rename shows in the TUI; trigger: the Codex port has landed. Evidence: codex report section 4.
- `just release` is refused under Claude Code 2.1.336 and later: the toolkit's strict validation of the dist tree fails on the `bin/` warning, which only this repo's `validate-plugin` accepts. Trigger: the next release, or a toolkit release answering claude-plugin-dev/inbox/2026-12-04-brief-strict-validate-bin-warning.md.
