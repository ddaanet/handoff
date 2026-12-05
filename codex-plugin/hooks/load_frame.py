"""SessionStart hook: inject the task frame into a Codex session.

Fires on `startup`, `clear` and `compact` (hooks.json). The root is found by
`_root` from the payload's `cwd`, bounded by the git root: the test
`validate_root` in checkpoint.py applies to the cwd it runs in, which the skill
makes the project root, while a session can start below it. No frame text is
read from above the repository, so a file in a shared ancestor (`/tmp`, `/`) is
never injected; outside a repository only the cwd itself is considered. With no
root nothing is printed. The frame is the Claude loader's (`handoff_frame` in
scripts/_lib_frame.sh): a timestamp header, then each of TASK.md and TODO.md
that has a body by `is_empty_body`, inlined with its trailing newlines dropped,
and a missing half named after it. A path that is a symlink, dangling or not, is
absent: never read, since a repository can commit a link to anything readable. A
file that is not a regular readable UTF-8 file has no body either. Nothing is
printed when neither half has one. No fitting: over Codex's context cap the host
shows a preview and a path to the full text.
"""

from __future__ import annotations

import json
import sys
import time
from pathlib import Path

from _checkpoint_lib import is_empty_body


def main() -> int:
    """Print the SessionStart output for the payload on stdin, if any frame."""
    cwd = json.load(sys.stdin).get("cwd")
    if not isinstance(cwd, str) or not cwd:
        return 0
    root = _root(Path(cwd))
    if root is None:
        return 0
    task = _body(root / "TASK.md")
    todo = _body(root / "TODO.md")
    if task is None and todo is None:
        return 0
    frame = "# Task — " + time.strftime("%Y-%m-%d %H:%M:%S %z")
    if task is not None:
        frame += "\n\n" + task
    if todo is not None:
        frame += "\n\n" + todo
    if todo is None:
        frame += "\n\nNo todo."
    elif task is None:
        frame += "\n\nNo task frame."
    output = {
        "hookSpecificOutput": {
            "hookEventName": "SessionStart",
            "additionalContext": frame + "\n",
        }
    }
    print(json.dumps(output))
    return 0


def _root(cwd: Path) -> Path | None:
    """Return the project root for a session started in cwd, or None.

    Let G be the nearest of cwd and its ancestors where `.git` exists (file or
    directory). With a G, walk from cwd up to G inclusive and return the first
    directory holding `.git`, a regular TASK.md or a regular TODO.md (G at the
    latest). With no G, return cwd if it holds a regular TASK.md or TODO.md,
    else None. The walk never passes the git root, and outside a repository
    never leaves cwd: no frame text is read from above the repository, so a
    file in a shared ancestor is never injected.
    """
    git_root = next((d for d in (cwd, *cwd.parents) if (d / ".git").exists()), None)
    if git_root is None:
        return cwd if _has_file(cwd) else None
    for candidate in (cwd, *cwd.parents):
        if candidate == git_root or _has_file(candidate):
            return candidate
    return None  # unreachable: the walk reaches git_root


def _has_file(directory: Path) -> bool:
    """Return whether directory holds a regular TASK.md or TODO.md."""
    return (directory / "TASK.md").is_file() or (directory / "TODO.md").is_file()


def _body(path: Path) -> str | None:
    """Return the file's text without trailing newlines, or None if no body."""
    if path.is_symlink() or not path.is_file():
        return None
    try:
        text = path.read_text(encoding="utf-8")
    except (OSError, UnicodeDecodeError):
        return None
    if is_empty_body(text):
        return None
    return text.rstrip("\n")


if __name__ == "__main__":
    raise SystemExit(main())
