"""SessionStart hook: inject the task frame into a Codex session.

Fires on `startup`, `clear` and `compact` (hooks.json). The root is the nearest
directory, from the payload's `cwd` up, that holds `.git`, TASK.md or TODO.md:
the test `validate_root` in checkpoint.py applies to the cwd it runs in, which
the skill makes the project root, while a session can start below it. With no
such directory nothing is printed. The frame is the Claude loader's
(`handoff_frame` in scripts/_lib_frame.sh): a timestamp header, then each of
TASK.md and TODO.md that has a body by `is_empty_body`, inlined with its
trailing newlines dropped, and a missing half named after it. A path that is a
symlink, dangling or not, is absent: never read, since a repository can commit a
link to anything readable. A file that is not a regular readable UTF-8 file has
no body either. Nothing is printed when neither half has one. No fitting: over
Codex's context cap the host shows a preview and a path to the full text.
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
    """Return the nearest of cwd and its ancestors that is a project root."""
    for candidate in (cwd, *cwd.parents):
        if (
            (candidate / ".git").exists()
            or (candidate / "TASK.md").is_file()
            or (candidate / "TODO.md").is_file()
        ):
            return candidate
    return None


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
