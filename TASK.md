## Current task

The Codex port's commits ask for escalation (`COMMIT_ESCALATION` in the host seam; the commit act's half not run live), and the port's `validate_root` refuses a cwd inside a git submodule (`git rev-parse --show-superproject-working-tree`; a non-git cwd still passes). Review is closed through the submodule check's fix. Next: the open decisions in TODO.md.
