## Open decisions

- Whether to drop a note in gitlore's inbox: under Codex, gitlore pushed unasked after the commit (checks 4b and 4c), and a sandboxed `gitlore-push` exited 0 printing "every store was already up to date" after a read-only FETCH_HEAD error, a false success. Evidence: plans/reports/2026-12-05-codex-live-smoke.md, check 4c.

## Remaining

- Rename `ddaanet/claude-plugins` to `ddaanet/plugins` on GitHub (one repo for every harness, decided on plans/reports/2026-12-08-harness-marketplace-survey.md), set the local clone's `origin`, then update the install line in README.md, the release wording in CLAUDE.md, the marketplace line in docs/design/release-infrastructure.md and memory/ddaanet/owned-projects.md. The catalog's `name` stays `ddaanet`, so `plugin@ddaanet` installs are unchanged. Trigger: my human partner runs the GitHub rename, which the auto-mode classifier refused to the agent.
- Triage inbox/2026-12-08-brief-keep-empty-task-todo-files.md: the checkpoint's `clear` writes a placeholder instead of removing `TASK.md`/`TODO.md`; open forks are the placeholder's form (a lone heading `is_empty_body` already skips) and whether `edit` replaces it or appends. Actionable now.
- Run live the port checks docs/design/agent-ports.md lists as not run: the Codex commit act's escalation sentence, agy's frame read line, the frame read under Vibe. Trigger: the next release that ships the ports.
- Codex port, step 6 of plans/2026-12-05-codex-port.md: the Codex catalog in the marketplace repo, a brief in its inbox and the file only on my human partner's word. Trigger: the GitHub rename above.
- `just release` is refused under Claude Code 2.1.336 and later: the toolkit's strict validation of the dist tree fails on the `bin/` warning, which only this repo's `validate-plugin` accepts. Trigger: the next release, or a toolkit release answering claude-plugin-dev/inbox/2026-12-04-brief-strict-validate-bin-warning.md.
- Probe Codex driving in a live TUI: a Stop hook queueing a continuation to its own thread (codex queue --thread), and whether an outside compact or rename shows in the TUI; trigger: the Codex port has landed. Evidence: codex report section 4.
