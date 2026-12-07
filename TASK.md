## Current task

Settled and reviewed on `dev`, unpushed: the Codex port's commits ask for escalation (`COMMIT_ESCALATION` in the host seam; the commit act's half not run live); the port's `validate_root` refuses a cwd inside a git submodule (a non-git cwd still passes); the port's `pending` reads the nearest `TODO.md` at or above the cwd, never past the git toplevel, the cwd's only outside git. Next: the open decisions in TODO.md.
