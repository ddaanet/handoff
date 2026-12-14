Before answering the first prompt of a session, read these five files whole
and follow what they say: `memory/MEMORY.md`,
`memory/ddaanet/shared-claude.md`, `CLAUDE.md`, `TASK.md`, `TODO.md` (from
inside a git submodule, the nearest `TASK.md` and `TODO.md` outside it, in
the superproject) — this
file exists for Vibe (which splices AGENTS.md verbatim and never reads
CLAUDE.md); Claude Code sessions get `CLAUDE.md` with its `@memory` import on
their own.

<!-- gitlore: managed -->
gitlore: the memory store is at memory — skills and commands that open it or run a command on it use this path; resolve it against the repository root.
