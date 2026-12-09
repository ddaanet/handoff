# handoff

Clear or compact a long Claude Code session without losing the thread.

Before a `/clear` or `/compact`, the plugin has Claude put the work in
progress on disk: the open decisions and remaining to-do items, plus the task
in hand. After the reset the files are injected back,
verbatim, except that `TODO.md` items may be cut to fit the hook-output limit, with a line saying so. If you ask, the plugin also runs the reset and resumes the work, so
you type nothing.

## What you get

- **A task frame that survives `/clear` and `/compact`.** `TASK.md` and `TODO.md` in your
  project root, loaded into the next session.
- **Files re-injected word for word.** The wrap-up saves both files before
  either reset and loads them again after.
- **Optional hands-off resets.** Ask for "clear and continue" or "compact and
  continue" and the plugin runs the command and resumes from the files.
- **Optional commit.** The wrap-up has Claude commit the two files with your
  work, or amend them into your last commit.
- **Plain files.** You can read and edit them; the plugin has no database and
  no network code.

## Install

```
/plugin marketplace add ddaanet/plugins
/plugin install handoff@ddaanet
```

This plugin was named `autodrive-handoff` in 0.25.0 and earlier. If you installed it as `autodrive-handoff@ddaanet`, run `/plugin uninstall autodrive-handoff@ddaanet`, then `/plugin install handoff@ddaanet`.

**Mistral Vibe and agy:** the same boundaries ship as a native plugin for
both, under `agent-plugin/` in
[the repository](https://github.com/ddaanet/handoff) — not installed
by this marketplace entry. From a clone of it, Vibe takes a copy of that
directory in `~/.vibe/plugins/`, agy runs
`agy plugin install ./agent-plugin`, and each reads the frame through the
project's AGENTS.md (`agent-plugin/README.md` has the steps). The transitions
are prepared, not driven: the user types the `/clear` or pastes the `/compact`
line.

**OpenAI Codex CLI:** the same boundaries ship as a Codex plugin. The plugin is the
built tree, not a checkout of `codex-plugin/`, whose skills and hook library
are generated. A Codex marketplace serves the built tree and its location is
published with the next release. Then add the marketplace and install:

```
codex plugin marketplace add <marketplace>
codex plugin add handoff@<marketplace>
```

`<marketplace>` is `owner/repo[@ref]` or a git URL, and the name
after the `@` is the one the marketplace is registered under. The plugin's
SessionStart hook loads the frame at `startup`, `clear` and `compact`, but
Codex runs a plugin hook only once you review it: open `/hooks` and approve
it, and again after an update that changes it. The skills are
`handoff:handoff`, `:precompact`, `:autoname` and `:pending`, typed
`$handoff:handoff` since Codex has no slash spelling for a plugin
skill. Transitions are prepared, not driven: type the `/clear`, or the bare
`/compact` the `precompact` skill ends on.

## Use it

Ask in plain words, or invoke a skill:

| skill | use it |
|---|---|
| `/handoff:handoff` | before a `/clear` |
| `/handoff:precompact` | before a `/compact` |
| `/handoff:autoname` | to name the session, and nothing else |
| `/handoff:pending` | to list the open decisions and remaining todos already loaded, with no tool calls unless the loaded frame was cut short |

Examples of what to say:

| You say | What happens |
|---|---|
| "save handoff", "wrap up" | Files written and session renamed; you run `/clear` yourself. |
| "handoff and continue" | Files written and session renamed, then cleared and resumed. |
| "handoff, commit" | Files written, then committed together with the session's work. |
| "handoff, amend" | For work already committed: the updated files are folded into that last commit. |
| "handoff and release" | The release's reviews and fixes first, then the files written, then the release, whose commit includes them. |
| "handoff, commit, continue" | The commit, then the clear and the resume. |
| "precompact" | Files written; you run `/compact` yourself. |
| "compact and continue" | Files written, then `/compact` runs and the work resumes. |

The commit is recognised by meaning, not by keyword: "handoff and ci" counts.
Commit and amend combine with continuing in the same way.

## What to expect

**Clear.** The wrap-up writes `TASK.md` (the task and where it stands, at most
1000 characters of prose) and `TODO.md` (open decisions and remaining items, at
most 800 characters each; finished items are dropped), and the session is renamed when your turn ends.
With "continue", it is also cleared. The fresh session starts with both files
injected, and the plugin submits one fixed prompt to resume.

**Compact.** The wrap-up writes `TASK.md` and `TODO.md` as at a clear, and
both survive the compaction. Whatever must survive word for word goes in
them. With "continue", `/compact` runs when your turn ends, both files are
re-injected and the work resumes.

**Memory.** If your repository uses
[gitlore](https://github.com/ddaanet/gitlore), the wrap-up also sends the agent
to gitlore's `gitlore:commit` skill to commit uncommitted memory: it drafts the
summary and waits for your approval before any clear or compact. This needs a
gitlore that ships that skill. When the wrap-up also commits, that commit
includes the memory pointer the skill staged.

**When it does not run.** If the transition could not run, you are told at
your next prompt, with the commands to run by hand. That happens on Claude
Code older than 2.1.287, under `--safe-mode`, or where an organization manages
Claude Code and does not list the plugin in managed settings.

**A prompt sent while the wrap-up turn still runs.** A prompt you send before
that turn ends does not make the transition look stale. A pending title is
kept and applied when the turn ends. A pending `/clear` or `/compact` is
cancelled, since the context it would discard now holds a prompt the files do
not: you are told `transition cancelled`, and the agent answers the prompt and
runs the handoff again. Interrupting the turn and then sending a prompt is a
different case, handled as in the paragraph above.

**Finishing.** Run the handoff again with nothing outstanding to clear both
files. They are ordinary tracked files and ride your next commit.

Use compact when the work continues past a long session, and clear when the
thread itself should restart. Compacting right before `/clear` wastes the
compaction.

## Limitations

- One session per project root at a time. Sessions sharing a root share
  `TASK.md`, `TODO.md` and `.claude/autodrive`, and the later wrap-up wins.
  Give parallel sessions a git worktree each.
- Do not share one `.claude/` between roots.
- Another handoff plugin, `ddaa-handoff`, answers many of the same phrases,
  and `ddaa-passation` is its French counterpart. Enable one handoff provider
  per project.

## Requirements

- Claude Code 2.1.287 or newer (the plugin's mod runs the transition)
- Where an organization manages Claude Code, the transitions run only if the
  organization lists the plugin in managed settings. Without that, the files
  and their injection still work; clear and compact are left to you
- `python3` and `jq` in `$PATH`

## What the plugin runs and writes

Everything the plugin starts, submits and writes, checked against its code.
It has no network code. Text that reaches the conversation, such as the
injected `TASK.md` and `TODO.md`, is sent to the model like any other context.

### Programs it starts

No binary is shipped. Every program is `bash`, `python3` or `jq` over the
plugin's own `scripts/` and `bin/`, plus coreutils and read-only `git`.

| Where | Program | Purpose |
|---|---|---|
| `SessionStart` hooks | `bash scripts/session-pointer.sh`, `load-handoff.sh`, `load-compact.sh` | inject the files, clean up |
| `UserPromptSubmit` hook | `bash scripts/report-drive-failure.sh` | report a failed or stale transition, cancel one a prompt arrived before, note session-root drift |
| `PreToolUse(Write\|Edit)` hook | `bash scripts/write-guard.sh` | deny writes to `.claude/autodrive` |
| `PreToolUse(Bash)` hook | `bash scripts/inject-checkpoint-root.sh` | see below |
| Mod, at a prompt after your turn ended | `bash <plugin>/scripts/drive-take.sh <cwd> <session-id>`, then `bash <plugin>/scripts/drive-cancel.sh <cwd> <session-id> <kind>` | take the armed transition, then cancel a `/clear` or `/compact` your prompt arrived before (a `/rename` still runs) |
| Mod, at turn end | `bash <plugin>/scripts/drive-take.sh <cwd> <session-id>` | take the armed transition |
| Agent's Bash tool | `handoff-checkpoint`, `handoff-approved` | write the files; release a held transition |

The mod skips `drive-take.sh` only when the turn ended in the session root
and `.claude/autodrive` does not exist. Otherwise it runs it, and it prints
nothing when no transition is armed for this session. The mod runs no git or
network code.

`git` is read-only and runs only inside `handoff-checkpoint`, to learn whether
a gitlore memory submodule has uncommitted changes:
`git config --file .gitmodules submodule.gitlore-memory.path`, then
`git -C <memory> status --porcelain`. It commits nothing: memory is committed
through gitlore's skill.

### What the mod submits

`.claude/autodrive` holds only a kind (`rename`, `clear`, `compact` or
`prepare`), a `continue` flag and one argument, a session title or a
one-line focus directive. It holds no command and no prompt text. The commands
and the one prompt are literals in the mod (`hooks/handoff.ts`), which runs
them only for the session the file names as its owner:

- `/rename <title>`
- `/clear`
- `/compact`, or `/compact <focus>`
- the one prompt the plugin ever submits, when the file says to continue:

  ```
  Continue where the previous context stopped.
  ```

So whatever writes the file can reach `/rename`, `/clear` and `/compact` with
a free-text argument, plus that fixed prompt, and nothing else: a `/plugin`
line in the file is only the argument of one of those. The `PreToolUse(Write|Edit)` guard denies the
agent a direct `Write` or `Edit` to the file; it does not cover other ways of
writing it, which is why the bound is in the mod and not in the guard.

The mod does not read the prompt box, and text you have typed there is left
alone. A rejected command stops the sequence and is reported at your next
prompt. The file's reader refuses a kind or shape it does not know.

### The `PreToolUse(Bash)` rewrite

When a Bash command contains `handoff-checkpoint` or `handoff-approved`, the
hook rewrites it to `export HANDOFF_ROOT=<root>; <original command>`. It makes
no permission decision: your usual permission rules apply. Other commands are
left alone.

For those two commands the hook also records the id of the turn they run in,
in `/tmp/claude/handoff-prompt-<session id>`, so that a prompt sent while that
turn runs can be told from one sent after an interruption. A failure to write
it changes nothing else.

Because the rewritten command starts with `export`, a prefix rule for the
command name alone does not match it, and you are prompted (a headless `-p`
run is denied). To run the checkpoint without a prompt, allow all three in
`.claude/settings.json`:

```json
{
  "permissions": {
    "allow": [
      "Bash(handoff-checkpoint:*)",
      "Bash(handoff-approved:*)",
      "Bash(export HANDOFF_ROOT=*)"
    ]
  }
}
```

### Files it writes

| File | Purpose |
|---|---|
| `TASK.md`, `TODO.md` (project root) | the task frame; plain tracked files |
| `.claude/` | created by `handoff-checkpoint` when absent |
| `.claude/autodrive` | the transition to carry out; composed only by `handoff-checkpoint`; past that, the plugin's own scripts only rewrite its state line or remove it, and direct writes are denied by the `PreToolUse(Write\|Edit)` guard |
| `.claude/autodrive.failed` | written by the mod when a command is rejected; consumed at your next prompt |
| `.claude/autodrive.swept` | one line per stale or cancelled transition file removed; last 50 kept |
| `/tmp/claude/handoff-drift-<session id>` | marker so a session-root drift note appears once; `/tmp/claude` is created mode 0700 and markers older than 7 days are deleted |
| `/tmp/claude/handoff-prompt-<session id>` | the id of the turn that last ran `handoff-checkpoint` or `handoff-approved`; written by the `PreToolUse(Bash)` hook, read by the prompt hook, deleted after 7 days |

`TASK.md`, `TODO.md`, `.claude/autodrive` and `.claude/autodrive.swept` are
each written through a temporary sibling file renamed over the name. While the
plugin reads or changes `.claude/autodrive` it holds a lock on `.claude/`
itself, which leaves no file. An `autodrive.lock` that an earlier version left
there is unused and safe to delete.

It also reads, never writes, the modification time of the owning session's
transcript, to tell a live session from a dead one.

### What it does not do

- No network call.
- No `git commit`, `git push` or any git command that changes anything. When
  you ask for a commit, the agent makes it under your permission rules.
- No prompt other than the one above, and no slash command other than
  `/rename`, `/clear` and `/compact`: the file selects among them and cannot
  add one.

## Privacy

The plugin collects no data, makes no network calls and pushes nothing. It
writes only local files, chiefly `TASK.md` and `TODO.md` in your project, and
they stay until you or the next checkpoint clear them. [What the plugin runs
and writes](#what-the-plugin-runs-and-writes) lists every file.

## Uninstall

```
/plugin uninstall handoff@ddaanet
```

## Further reading

[`skills/handoff/SKILL.md`](skills/handoff/SKILL.md) and
[`skills/precompact/SKILL.md`](skills/precompact/SKILL.md) are the protocols the
agent follows; both also hold the templates for the two files they
write.

## Development

The
[design hub](https://github.com/ddaanet/handoff/blob/main/docs/design.md)
and its nodes hold the design, among them how the mod drives the transition
(the sentinel, stale-file handling, sessions sharing a root) and the checkpoint
directive (memory commits, held and armed transitions).

## License

MIT
