# handoff, for Mistral Vibe and agy

The native port of the handoff plugin for Mistral Vibe and agy
(Google Antigravity CLI). Same boundaries, same frame files, one narrower
mechanism: nothing a plugin ships can run a transition on either host, so it
is prepared on disk and the user types the `/clear` or pastes the `/compact`
line themselves. The project's AGENTS.md is what puts the frame in the fresh
session.

## What the hosts share

- **No driven transitions.** Nothing here can type `/clear`. Vibe parses a
  plugin's hooks but never runs them, and its hook surface
  (`post_agent`/`pre_tool`/`post_tool`) has no SessionStart, Stop or
  PreCompact. Under agy a `/compact` injected by a hook arrives as literal
  text, and no way to submit a prompt into the running TUI was found. So the
  mod, the sentinel in `.claude/autodrive`, the write guard and the hold
  predicate have no counterpart, and the payload carries no transition flag
  (`clear`, `compact`, `continue`). The skills' closing lines name the command
  for the user instead.
- **The frame comes through AGENTS.md.** Both hosts read it and neither reads
  CLAUDE.md. One read line in the project's `AGENTS.md` tells the agent to
  read the two files at the session's first prompt:

  ```
  Before answering the first prompt of a session, read TASK.md and TODO.md
  in the project root (from inside a git submodule, the nearest ones outside
  it, in the superproject); they
  are the current task frame and the only thing that survives the /clear.
  ```

  The read is a tool result in the history, so an edit to either file during
  the session does not change what precedes it. After a `/compact`, the
  `/compact` line `precompact` prints already tells the next turn to read both
  files. The read line fires only at a session's first prompt, so after a
  bare `/compact` or the host's automatic compaction nothing re-reads them:
  ask the agent to re-read `TASK.md` and `TODO.md`, or run `precompact` before
  compacting.
- **One manifest, one write path.** `checkpoint.py` and its three modules
  live in `scripts/` of the installed plugin and a copy ships inside each
  caller skill directory, invoked through the base directory: the directory
  holding the SKILL.md just loaded. `TASK.md` and `TODO.md` keep the Claude
  plugin's templates and caps: 1000 characters of prose for the task, 800
  characters for each `TODO.md` item.
- **Nothing drives the compaction.** `precompact` flushes memory and
  writes `TASK.md` and `TODO.md`, as `handoff` does, then ends on a
  `/compact` line for you to paste. Its text guides the summary to state the
  current task and next action and to point at the two files instead of
  reproducing them. Add a focus to the line yourself if you want one.
- **`autoname` runs from any directory**; it needs no project root.
- **Memory** rides [gitlore](https://github.com/ddaanet/gitlore), which
  publishes memory through git. The boundaries write durable facts through
  `gitlore:memory-writing`, and when the repo's `gitlore-memory` submodule is
  dirty, the boundary's memory directive sends the agent to `gitlore:commit`,
  which shows you a summary and commits on your approval; under with-commit
  the commit carries the memory pointer. The `/clear` or `/compact` line comes
  only after that commit, so type it when it is shown. A repo that mounts that
  submodule needs gitlore installed on the host: without it the boundary cannot
  commit the memory.

The four skills:

| skill | use it |
|---|---|
| `handoff` | before a `/clear` |
| `precompact` | before a `/compact` |
| `autoname` | to decide a session title; the user runs `/rename` with it |
| `pending` | to list the open decisions and remaining todos, read from `TODO.md` |

Both hosts type a skill as `/handoff:<skill>`. (Vibe turns a `-` in the
manifest name to `_`; this name has none.)

## Mistral Vibe

### Install

1. **Copy the plugin into a plugins directory**, from the root of a clone of
   this repository.

   ```
   rm -rf ~/.vibe/plugins/handoff
   mkdir -p ~/.vibe/plugins
   cp -R agent-plugin ~/.vibe/plugins/handoff
   ```

   The `rm -rf` makes the same three lines the update: without it, a
   second `cp -R` nests `agent-plugin/` inside the old install. The frame
   files in your project are kept as they are.

   (`.vibe/plugins/` in a trusted project works too; there it wins over the
   user scope on name collisions.) Run `/reload-plugins` in a running
   session, or restart.

2. **Add the read line to the project's `AGENTS.md`**, the one under "What
   the hosts share". Vibe splices AGENTS.md verbatim and reads no CLAUDE.md,
   and the line is what injects the frame into the fresh session.

   A headless run (`vibe -p`) in a folder Vibe does not trust ignores the
   project's AGENTS.md, so there the line, and with it the frame, is
   skipped without a word. Trust the folder before driving it headless —
   an interactive session, or `--trust` on the headless invocation (it
   trusts the working directory for that run only).

### Memory

Vibe has no native memory system. gitlore installs natively under Vibe, its
`scripts/vibe/install.sh` run in each repository that uses it, since it also
wires that repository's `AGENTS.md` memory-store block and hooks (see its own
README).

## agy

### Install

From the root of this repository:

```
agy plugin install ./agent-plugin
```

It installs the four skills to `~/.gemini/config/plugins/handoff`.
Running the same command again replaces the installation and drops stale
files, so it is also the update. The frame files in your project are kept as
they are.

### The frame

Add the same read line as under Vibe (see "What the hosts share") to the
project's `AGENTS.md`. agy also expands `@[Task frame](TASK.md)` includes into
the system prompt, but this plugin does not use them: an edit to `TASK.md` or
`TODO.md` during a session then changes the system prompt, which by prefix
caching probably voids the prompt cache for the rest of the conversation, and
both files are edited mid-session. The read line keeps the frame in history,
where an edit does not touch it. If you set up the earlier
`@[Task frame](TASK.md)` and `@[Todo list](TODO.md)` lines, delete them from
`AGENTS.md`: they keep a system-prompt copy that probably voids the prompt
cache on every edit. The read line is run live under agy (it reads both files
before the first answer); Vibe uses the same line.

### Memory

`gitlore:commit` works under agy, and is the only gitlore skill that was run
there. The `gitlore-commit` helper is not on PATH, so the skill runs it by path,
from the gitlore plugin's `bin/`. The memory commit may need to run outside
agy's terminal sandbox: in the live test `.git` was read-only inside it, and the
approved commit succeeded when the agent repeated it outside.

## One project, both hosts

A project used with both hosts carries the one read line in its `AGENTS.md`.
