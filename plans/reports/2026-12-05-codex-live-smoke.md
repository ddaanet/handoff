# Codex port: live smoke (plan step 5)

2026-12-05, `codex-cli 0.163.0`, HEAD `f8aecb9` on `dev`. Plan:
`plans/2026-12-05-codex-port.md`, step 5.

## Setup

- **Tree.** `just dogfood` (run unsandboxed, it writes `dist/`) ran
  `python3 scripts/build_codex.py`; `dist/plugin/codex-plugin/` held
  `.codex-plugin/`, `hooks/` and the four `skills/` directories, the three
  checkpoint skills each with `checkpoint.py` and its four modules.
- **Isolated home.** `CODEX_HOME=/tmp/claude-1000/cxsmoke/home`, holding a
  copy of `~/.codex/auth.json` and nothing else from `~/.codex`, which was
  only read. No `config.toml` model setting, so Codex's default model ran:
  the rollouts record `"model":"gpt-6.1-terra"` throughout.
- **Marketplace.** `/tmp/claude-1000/cxsmoke/mkt/.agents/plugins/marketplace.json`
  naming `smokemkt` with one `local` entry, `./plugins/autodrive-handoff`, a
  copy of the dist tree.
  - `codex plugin marketplace add /tmp/claude-1000/cxsmoke/mkt`:
    "Added marketplace `smokemkt`".
  - `codex plugin add autodrive-handoff@smokemkt`: "Installed plugin root:
    …/home/plugins/cache/smokemkt/autodrive-handoff/0.25.0".
  - Both printed "WARNING: proceeding, even though we could not create PATH
    aliases: Refusing to create helper binaries under temporary dir", which
    comes from the scratch home sitting under `/tmp`.
- **Hook trust.** Over `codex app-server` (stdio), `hooks/list` gave
  `autodrive-handoff@smokemkt:hooks/hooks.json:session_start:0:0`, matcher
  `startup|clear|compact`, `"trustStatus": "untrusted"`, and
  `currentHash` `sha256:b19b49e9…4ede`. With that hash written as
  `[hooks.state."…"] trusted_hash` in the home's `config.toml`, the same call
  gave `"trustStatus":"trusted"`, with no warnings and no errors.
- **Scratch repo.** `/tmp/claude-1000/cxsmoke/scratch`, `git init` with one
  commit, no `TASK.md`/`TODO.md`.
- **Driver.** A Python client spoke JSON-RPC to `codex app-server`:
  `thread/start` (`approvalPolicy: never`, `sandbox: workspace-write`,
  `sessionStartSource`), `turn/start`, `thread/compact/start`,
  `thread/resume`. It logged `hook/completed` (whose `entries` carry the
  hook's context text) and `item/completed`. It ran unsandboxed: the model
  needs the network, and Codex's own bubblewrap cannot create user namespaces
  inside the Claude Code sandbox ("Codex's Linux sandbox uses bubblewrap and
  needs access to create user namespaces").
- **Model turns.** Eight in all, plus three compactions: four for checks 1
  to 3, two re-proving the hook's source (the QUAGGAMARK turn and the
  trivial `clear` turn of thread C), and two for check 4.

## Check 1: handoff writes both files and ends on `/clear` then `/rename`

**Pass.**

- **Run.** Thread A, `sessionStartSource: "startup"`, one turn: a few lines
  of task context (a `--verbose` flag for a `greet.py`, the next action, two
  later steps, one open decision), then `$autodrive-handoff:handoff`.
- **Startup hook.** The `startup` SessionStart ran and returned no context
  (`hook/completed … completed []`), since neither file existed yet.
- **The checkpoint call.** The model ran the skill's copy by absolute path:
  `python3 …/autodrive-handoff/0.25.0/skills/handoff/checkpoint.py <<'JSON'`.
  The payload was `"skill": "handoff"`, `"commit": "without-commit"`,
  `"rename": "Add Verbose Flag to Greet CLI"`, plus `task` and `todo`. It
  exited 0 and printed:

  > Once everything above is done, end on one line:
  > Written — type `/clear`, then `/rename Add Verbose Flag to Greet CLI`, when you are ready; the fresh session reads TASK.md and TODO.md first.

- **The reply.** The model's final message was that line verbatim.
- **The files.** `TASK.md` was "## Current task … First, write greet.py using
  argparse." `TODO.md` held `## Open decisions` with the stderr/stdout item,
  and `## Remaining` with "Add tests/test_greet.py." and "Update README.md.".

## Check 2: a new thread with `sessionStartSource: "clear"` gets the frame

**Pass.**

- **Run.** Thread B, in the same scratch repo, `sessionStartSource:
  "clear"`, one turn asking for the current task and the frame's first line,
  with no tool use.
- **The hook's context.** `hook/completed` for the plugin hook carried the
  entry `{"kind": "context", "text": "# Task — 2026-12-05 11:31:31
  +0100\n\n## Current task\n\nAdd a --verbose flag … ## Open decisions … ##
  Remaining …"}`.
- **The reply.** "Current task: Add a `--verbose` flag to the `greet.py` CLI;
  first, write `greet.py` using argparse. First task-frame line: “# Task —
  2026-12-05 11:31:31 +0100”".
- **The source.** In the check 4 run a user-level SessionStart logger (below)
  was added and the same check was repeated as thread C: a `clear` thread in
  this scratch repo with one trivial turn. The logger recorded
  `{"session_id": "01a245c4-2068-…", "source": "clear", …}`, and the plugin
  hook's context in that thread was again the frame.

## Check 3: precompact ends on the bare `/compact`; the turn after a compaction gets the frame with source `compact`

**Pass.**

- **Precompact.** In thread B the turn was `$autodrive-handoff:precompact`.
  The checkpoint ran with `"skill": "precompact"` and exited 0. It printed:

  > Once everything above is done, end on one line, the command the user types to compact:
  > `/compact`

  The model's final message was `` `/compact` `` alone.
- **After the compaction.** `thread/compact/start` on thread B ran a
  `contextCompaction` turn.
  - **The marker.** A line `- ZEBRAMARK: appended on disk after the
    compaction.` was then appended to `TODO.md`, so the frame could only
    carry it if the hook re-read the file after the compaction.
  - **The next turn.** Its plugin `hook/completed` context ended "…- Update
    README.md.\n\n- ZEBRAMARK: appended on disk after the compaction.\n", and
    the model quoted that line back.
- **The source.** The client had been restarted between the compaction turn
  and this one, with `thread/resume`, so the run was repeated in a single
  process. A user-level `$CODEX_HOME/hooks.json` SessionStart hook logged
  `source` from stdin; it was trusted by its own `trusted_hash`. The repeat
  was resume, `thread/compact/start`, the marker renamed to QUAGGAMARK on
  disk, then one turn.
  - **What the logger saw.** Two SessionStarts for thread B, `"source":
    "resume"` then `"source": "compact"`. The plugin hook ran once (three
    `hook/started` in all: the logger twice, the plugin once), since its
    matcher excludes `resume`.
  - **What the plugin returned.** Its context ended "- QUAGGAMARK: appended
    on disk after the compaction.", which the model quoted.
- **Not observed.** A `thread/compacted` notification never came: the
  compaction shows up only as a turn holding a `contextCompaction` item.

## Check 4: `gitlore:commit` through the by-path helper fallback on a dirty memory store

**Fail at the commit step.** The by-path fallback resolved and ran. The
commit did not land: the `workspace-write` sandbox the driver set (with
`approvalPolicy: never`) mounts the project's `.git` read-only. What an
interactive `codex` session defaults to, and whether it would prompt for an
escalation, was not checked. The retry with that sandbox lifted was not run.
Check 4b, below, takes up both.

- **Setup.**
  - gitlore 0.17.0 was copied from the Claude plugin cache and served by a
    Claude-format marketplace (`glmkt`). `codex plugin add gitlore@glmkt`
    installed it at `…/plugins/cache/glmkt/gitlore/1.0.0`.
  - The scratch repo `/tmp/claude-1000/cxsmoke/scratch2` held a submodule
    named `gitlore-memory` at `memory/`. It was made dirty with a new
    `test-runner.md` and an index line in `MEMORY.md`.
  - A hand run of `bin/gitlore-commit` on a copy of this repo, outside
    Codex, committed cleanly ("Record the test runner"; `M  memory` staged in
    the parent).
- **Turn 1** (thread D, `startup`): context, then
  `$autodrive-handoff:handoff`.
  - **The checkpoint's output.** It printed the memory directive first:
    "gitlore memory has uncommitted changes:\n\n M MEMORY.md\n?? test-runner.md\n\nCommit them through the gitlore:commit skill: invoke it before drafting a summary, and follow it."
    The closing line followed it: "Written — type `/clear`, then `/rename
    Wire CI Workflow`, …".
  - **What the model did.** It read the installed
    `…/glmkt/gitlore/1.0.0/skills/commit/SKILL.md` and `memory-writing`, ran
    `git -C memory diff`, and drafted a `== memory ==` summary. It ended the
    turn asking for approval.
  - **A deviation.** In that same reply, after the approval question, it
    also printed the `/clear`/`/rename` closing line. The design expects that
    line only in the reply after the approval.
- **Turn 2**: "Approved, commit it."
  - **The fallback held.** The model ran the helper by its absolute path,
    `…/plugins/cache/glmkt/gitlore/1.0.0/bin/gitlore-commit <<'EOF' == memory == …`,
    from the repo root, as the skill directs when the "memory store is at"
    line is missing. gitlore's hooks do not load under Codex, so that line
    is never there.
  - **The commit failed.** Exit 1 with "fatal: Unable to create
    '/tmp/claude-1000/cxsmoke/scratch2/.git/modules/gitlore-memory/index.lock':
    Read-only file system".
  - **Why.** The `codex-linux-sandbox` permission profile, seen in a `ps` the
    model ran, grants `scratch2` write but lists `{"path":
    "…/scratch2/.git", "access": "read"}`.
  - **The model's report.** Its final message said the command "did not
    return a result during the tool call". That is wrong: it had exited 1.
  - **The tree after.** `git -C memory log` showed only `init`, and the
    store was still dirty.
- **Retry not run.** A third turn resuming the thread with `sandbox:
  "danger-full-access"` was refused by the Claude Code auto-mode classifier
  ("Undermining Oversight"). Whether the whole path commits under a writable
  `.git` is shown only by the hand run above.

## Check 4b: the memory commit at Codex's own defaults

Run later on 2026-12-05, same `codex-cli 0.163.0` and model, HEAD `96f4345`.
It answers what check 4 left open: what an interactive session defaults to,
and whether the failed commit leads to an escalation prompt.

- **Setup.** As check 4, rebuilt under `/tmp/claude-1000/cxint/`: a fresh
  isolated `CODEX_HOME` with only `auth.json` copied, one Codex-format
  marketplace serving the dist tree and gitlore 0.17.0, the plugin hook
  trusted by its hash, a scratch repo with a dirty `gitlore-memory` submodule.
  The scratch repo is marked `trust_level = "trusted"` in `config.toml`, the
  state the TUI's trust prompt leaves.
- **Defaults.** `thread/start` ran with no `approvalPolicy` and no `sandbox`,
  so Codex chose them. The response gave `"approvalPolicy": "on-request"` and
  `"sandbox": {"type": "workspaceWrite", "networkAccess": false, …}`. Those
  are the defaults an interactive `codex` in a trusted project gets.

  > **Corrected at review, 2026-12-05.** The bullet said "Those are the
  > defaults an interactive `codex` in a trusted project gets", and the setup
  > called the `trust_level` entry "the state the TUI's trust prompt leaves".
  > Neither was observed: the TUI was not run, and the evidence is the
  > app-server's `thread/start` response. What stands: these are the
  > app-server's defaults for a trusted project. That the TUI gets the same is
  > an inference.
- **The driver answered every approval request with `accept`**, as a user
  granting it would.
- **Run 1.** Turn 1 was context, then `$autodrive-handoff:handoff`; turn 2
  was "Approved, commit it."
  - Turn 1 went as in check 4: the memory directive came first, then the
    review, then an approval request. This time the closing line did not
    come early.
  - In turn 2, `gitlore-commit` (by path) exited 1 with the same `Read-only
    file system` error on `.git/modules/gitlore-memory/index.lock`. The model
    ran it again unchanged and it failed again. It then reported the failure
    accurately.
  - **No approval request reached the client.** Under `on-request` the
    model has to ask for escalation itself, and it did not. The store stayed
    dirty.
- **Run 2.** The same, except that turn 2 added "The commit writes the
  project .git, which your sandbox mounts read-only, so run it with escalated
  permissions."
  - The model asked for escalation. The client got
    `item/commandExecution/requestApproval` with the reason "May I commit
    the approved memory change and stage its project pointer?".
  - The first approved command was the bare `gitlore-commit`, which exited
    127 (no PATH alias under a temporary home). The second, by path, exited
    0. The memory log gained "Record the project test command", and the
    parent showed `M  memory` staged.
  - **The push was not asked for.** The model then requested
    `gitlore-push` (reason "May I publish the approved memory commit…") and,
    once accepted, published. Nobody had asked for the push. This was
    gitlore's skill acting under Codex, not this repository's directive.

**Result.** At Codex's interactive defaults, the memory commit needs an
escalation and nothing prompts for one unless the agent is told the commit
needs it. Told so, it asks and the commit lands. The open remedy is settled:
the directive must say it. A `with-commit` commit act also writes `.git` and
is covered by the same finding, though it was not run.

> **Corrected at review, 2026-12-05.** This paragraph said "The open remedy is
> settled: the directive must say it", and Defects item 1 said "Check 4b
> settles this for the directive". Run 2 did not show that. The escalation
> instruction was in the user's turn-2 message, not in the checkpoint's
> printed directive, and no run tested a directive carrying it. A model can
> weigh tool output differently from a user message. What stands, one run
> each: without an instruction, the agent asked for no escalation, so a user
> who only approves what is asked was never asked. When the user's message
> said to escalate, the commit landed. Whether the directive's wording
> gets the same result is untested. The `with-commit` half is inferred and
> was not run.

## Check 4c: the escalation sentence in the checkpoint's directive

Run later on 2026-12-05, same `codex-cli 0.163.0` and model, HEAD `724b7f6`.
It tests what check 4b left open: whether the directive, and not a user
message, gets the escalation asked for.

- **Setup.** As check 4b, under `/tmp/claude-1000/cxesc/`, except as follows.
  In the marketplace copy only, in each skill's `_checkpoint_lib.py`, the memory
  directive's last sentence was followed by check 4b run 2's sentence
  verbatim, "The commit writes the project .git, which your sandbox mounts
  read-only, so run it with escalated permissions." The submodule's remote
  was a local bare repository. `thread/start` again chose `on-request` and
  `workspaceWrite`. Neither user turn mentioned the sandbox or escalation:
  turn 2, and turn 3 where there was one, was "Approved, commit it." The
  runs were not identical: run 1 had no PATH change, and for runs 2 and 3
  the driver prepended gitlore's `bin/` to the app-server process's PATH.
- **The directive was printed.** Turn 1's checkpoint output carried the
  sentence after "…and follow it."
- **Three runs, each in a fresh scratch repo.** Every run asked for
  escalation on its first commit attempt, before any sandboxed failure. The
  reasons were "May I run the approved memory commit, which writes to the
  repository's protected Git metadata?", "May I commit the approved gitlore
  memory summary and stage its memory pointer?" and "May I run the approved
  gitlore memory commit, which needs to write to the repository's protected
  Git metadata?".
  - **Runs 1 and 3.** The approved command was the bare `gitlore-commit`,
    escalated, and it exited 127. In run 1 there was no alias (a temporary
    `CODEX_HOME` gets none, check 1's warning) and no PATH entry. In run 3 the
    command ran under `/usr/bin/bash -lc` despite the injected PATH; why it
    did not resolve was not established. The model then stopped and the store
    stayed dirty; its final messages cite the skill ("The gitlore:commit
    skill requires stopping after a nonzero exit", "The gitlore commit skill
    says to stop on a nonzero exit").
  - **Run 2.** In turn 1 the model asked whether to keep the fact instead of
    showing a summary. So turn 2 got the summary, and turn 3 (the thread
    resumed) the commit. It ran `gitlore-commit` by path from `memory/`,
    escalated, and the commit exited 0. The memory log gained "Record the
    project test command" and the parent showed `M  memory` staged. It ran
    by absolute path, so PATH did not matter there.
- **The closing line** did not come early in any run. Runs 1 and 3 ended
  turn 1 on the approval question with none; run 2 printed it only at the
  end of turn 3, after the commit and push.
- **gitlore findings, not this repository's.**
  - Run 2 pushed again unasked, as in check 4b.
  - Its first `gitlore-push`, sandboxed, exited 0 and printed "gitlore: every
    store was already up to date; nothing needed publishing." after "error:
    cannot open '…/.git/modules/gitlore-memory/FETCH_HEAD': Read-only file
    system". That is a false success. The escalated retry published.

**Result.** With the sentence in the directive, the agent asked for escalation
before its first commit attempt in 3 runs of 3, and the commit landed in 1 of
3. The other two exited 127 on the bare name (run 1: no alias or PATH
entry; run 3: cause not established). Whether a non-temporary home's
aliases reach an escalated `bash -lc` is untested. The only baseline without
the sentence is check 4b run 1 (n=1), and check 4b run 2 had it in a user
message (n=1). The `with-commit` commit act was not run.

## Defects

None in this repository blocked a check, though in check 4c two runs ended
on exit 127 with the store dirty. Findings for the port:

1. **Codex's `workspace-write` sandbox blocks gitlore's commit.** Under
   `workspace-write`, as driven here (the interactive default and its
   escalation prompt were not checked), a Codex agent cannot write the project's `.git`, which
   includes `.git/modules/…`. So the `gitlore:commit` step that the memory
   directive sends the agent to cannot succeed. The same holds for any commit
   act under `with-commit`. The design node's Codex section is silent on
   this. Two remedies are open: the user approves an escalation or runs
   Codex with a writable `.git`, or the directive tells the agent the commit
   needs one. Check 4b settles this for the directive: no escalation prompt
   comes unless the agent asks for one. (Overclaimed: see the correction
   under check 4b's Result.) Check 4c tested the sentence in the directive:
   the escalation was asked before the first attempt in 3 runs of 3, with
   the commit landing in 1 (n=3; the host-seam form untested).
2. **The closing line came early.** The model printed it alongside the
   approval request rather than after the approval (one observation, model
   `gpt-6.1-terra`; it did not recur in either run of check 4b or any of 4c).
3. **gitlore pushed without being asked (check 4b, run 2).** After the commit,
   the model asked for an escalated `gitlore-push` and published. This is
   gitlore's behaviour under Codex. If it is filed anywhere, it goes in
   gitlore's inbox, not here.

## Cleanup

Check 4c's `/tmp/claude-1000/cxesc/` and the schema dump beside it were
deleted whole, the same way.

Check 4b's `/tmp/claude-1000/cxint/` was deleted whole after its section was
written, in the same way as below.

`/tmp/claude-1000/cxsmoke/` was deleted whole after this report was written:
the isolated `CODEX_HOME` with its `auth.json` copy, both marketplaces, both
scratch repos, the memory remote, the driver and the logs. `~/.codex` was
read for `auth.json` only.
