"""SessionStart hook: inject the task frame into a Codex session.

Fires on `startup`, `clear` and `compact` (hooks.json). The root is found by
`_root` from the payload's `cwd`, or, when the cwd is inside a git submodule,
where `validate_root` in checkpoint.py refuses to write, from the directory
holding the submodule's toplevel, outside every submodule.
It is bounded by the nearest `.git` the user owns: the test `validate_root`
applies to the cwd it runs in, which the skill makes the project root, while a
session can start below it. Outside a repository only the cwd itself is
considered. With no root nothing is printed.
The frame is the Claude loader's (`handoff_frame` in scripts/_lib_frame.sh): a
timestamp header, then each of TASK.md and TODO.md that has a body by
`is_empty_body`, inlined with its trailing newlines dropped, and a missing half
named after it. A path that is a symlink, dangling or not, is absent: never
read, since a repository can commit a link to anything readable. A file that is
not a regular readable UTF-8 file has no body either. Nothing is printed when
neither half has one. No fitting: over Codex's context cap the host shows a
preview and a path to the full text.
"""

from __future__ import annotations

import json
import os
import subprocess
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

    A cwd inside a git submodule is first replaced by the directory holding the
    submodule's toplevel, its mount point's parent in the superproject, until
    the cwd is inside no submodule, so a submodule's own files are never read
    and a frame between the superproject's toplevel and the mount point is.

    Let G be the nearest of cwd and its ancestors whose `.git` exists (file or
    directory) and is owned by the current user. A `.git` owned by someone else
    is skipped and the search continues up: a stricter variant of git's
    `safe.directory` rule, where git refuses instead. With a G, walk from cwd up
    to G inclusive and take the first directory holding a regular TASK.md or
    TODO.md, else G; `.git` is not tested between cwd and G. With no G, take cwd
    if it holds a regular TASK.md or TODO.md. The directory taken must be owned
    by the current user, else there is no root. The ownership of the two files
    themselves is not checked.
    """
    while _superproject(cwd):
        top = next((d for d in (cwd, *cwd.parents) if (d / ".git").exists()), None)
        if top is None:
            break
        cwd = top.parent
    git_root = next((d for d in (cwd, *cwd.parents) if _owned_git(d)), None)
    root: Path | None = None
    if git_root is None:
        root = cwd if _has_file(cwd) else None
    else:
        root = next(d for d in (cwd, *cwd.parents) if d == git_root or _has_file(d))
    if root is None or os.lstat(root).st_uid != os.getuid():
        return None
    return root


def _superproject(directory: Path) -> Path | None:
    """Return the working tree of the superproject of directory's repository.

    None outside a submodule, and when git is missing or fails. The lookup runs
    git in the superproject, whose `core.fsmonitor` git would run as a command:
    the hook fires in a repository it has not vetted, so it is turned off.
    """
    try:
        found = subprocess.run(
            [
                "git",
                "-c",
                "core.fsmonitor=false",
                "rev-parse",
                "--show-superproject-working-tree",
            ],
            cwd=directory,
            capture_output=True,
            text=True,
            check=False,
        )
    except OSError:
        return None
    path = found.stdout.removesuffix("\n")
    return Path(path) if found.returncode == 0 and path else None


def _owned_git(directory: Path) -> bool:
    """Return whether directory holds a `.git` owned by the current user."""
    git = directory / ".git"
    return git.exists() and os.lstat(git).st_uid == os.getuid()


def _has_file(directory: Path) -> bool:
    """Return whether directory holds a regular TASK.md or TODO.md."""
    return any(
        not (path := directory / name).is_symlink() and path.is_file()
        for name in ("TASK.md", "TODO.md")
    )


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
