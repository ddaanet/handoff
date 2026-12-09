"""Plan layer for the port checkpoint.

Resolves each half of the wrap-up, the task and the todo, to a `FilePlan` before
anything is written, so every payload failure surfaces while the plans are being
resolved; `apply_plan` then performs them. Errors go through
`_checkpoint_lib.err`, which exits 2 naming the offending field.
"""

from __future__ import annotations

import os
import stat
import tempfile
from pathlib import Path
from typing import Literal, NamedTuple

import _checkpoint_lib as lib

HANDOFF_REL_TASK = "TASK.md"
HANDOFF_REL_TODO = "TODO.md"


class FilePlan(NamedTuple):
    """What one half will do to its file, resolved before anything is written.

    A NamedTuple so the record itself is frozen. `none` leaves the file as it
    is; a kept TODO.md is still read, for the entry cap.
    """

    act: Literal["write", "none"]
    path: Path
    body: str


def edited_body(field: str, path: Path, old: str, new: str) -> str:
    """Return path's content with old replaced by new, first occurrence only.

    Errors, naming field, if old is absent or ambiguous. Returns the replacement
    rather than writing it, which is what lets both lib.err() sites run while a
    plan is still being resolved, ahead of any write.
    """
    content = read_strict(field, path)
    count = content.count(old)
    if count == 0:
        lib.err(f"{field}.old_string", f"not found in {path}")
    if count > 1:
        lib.err(f"{field}.old_string", f"ambiguous, {count} occurrences in {path}")
    return content.replace(old, new, 1)


def check_target(field: str, root: Path, rel: str) -> Path:
    """Return the half's path, or error when its name cannot be handled.

    Errors, whatever the action, when the name is a symbolic link, which a write
    would follow to a file the checkpoint does not own, or a directory, which no
    write or removal can land on.
    """
    path = root / rel
    if path.is_symlink():
        lib.err(field, f"{rel} is a symbolic link, not a file")
    if path.is_dir():
        lib.err(field, f"{rel} is a directory, not a file")
    return path


def read_strict(field: str, path: Path) -> str:
    """Return path's text as UTF-8, or error naming field when it cannot."""
    try:
        return path.read_text(encoding="utf-8")
    except UnicodeDecodeError:
        lib.err(field, f"{path.name} is not valid UTF-8")
    except OSError as exc:
        lib.err(field, f"{path.name} cannot be read: {exc.strerror}")


def read_lenient(field: str, path: Path) -> str:
    """Return path's text for the entry cap, undecodable bytes replaced.

    Only how long its items run is asked, which a stray byte does not change.
    """
    try:
        return path.read_text(encoding="utf-8", errors="replace")
    except OSError as exc:
        lib.err(field, f"{path.name} cannot be read: {exc.strerror}")


def plan_task(root: Path, action: str, content: str) -> FilePlan:
    """Resolve the task write or clear to a plan.

    A content string is written as given; `clear` writes the placeholder, a
    heading alone, which the loader skips as it does an absent file.
    """
    path = check_target("task", root, HANDOFF_REL_TASK)
    if action == "clear":
        return FilePlan("write", path, TASK_PLACEHOLDER)
    return FilePlan("write", path, content)


def plan_todo(root: Path, action: str, content: str, old: str, new: str) -> FilePlan:
    """Resolve the todo write, edit, clear or keep to a plan.

    A content string and an edit's result are written as given, whatever is left
    in them; `clear` writes the placeholder. `edit` errors here, ahead of any
    write, when the file is absent or `old` does not occur in it exactly once.
    """
    path = check_target("todo", root, HANDOFF_REL_TODO)
    if action == "keep":
        return FilePlan("none", path, "")
    if action == "clear":
        return FilePlan("write", path, TODO_PLACEHOLDER)
    if action == "edit":
        if not path.is_file():
            lib.err(
                "todo.old_string",
                f"edit requested but {HANDOFF_REL_TODO} does not exist",
            )
        return FilePlan("write", path, edited_body("todo", path, old, new))
    return FilePlan("write", path, content)


# What `clear` leaves, an ATX heading alone: `is_empty_body` finds no body in
# it, so the next frame omits the half, and a file that stays keeps the next
# entry an ordinary edit instead of a recreated file.
TASK_PLACEHOLDER = "# No current task\n"
TODO_PLACEHOLDER = "# Empty todo list\n"


def body_after(plan: FilePlan) -> str:
    """Return the text the half holds once the plan is applied.

    A write's content, and for a plan that leaves the file alone the file as it
    stands (nothing when absent), read for the last only.
    """
    if plan.act == "write":
        return plan.body
    if not plan.path.is_file():
        return ""
    return read_lenient(plan.path.name, plan.path)


def apply_plan(plan: FilePlan) -> None:
    """Perform the write a plan names.

    A write lands through a sibling temporary file renamed onto the name, so it
    does not follow a symlink that appeared there after resolution refused one.
    A filesystem failure surfaces as it is, every payload failure having been
    found while the plans were being resolved.
    """
    if plan.act == "write":
        write_replacing(plan.path, plan.body)


def write_replacing(path: Path, body: str) -> None:
    """Write body at path through a sibling temporary file and os.replace.

    The rename swaps whatever is at the name, a link included, for the new file
    rather than writing through it. The new file keeps the mode of the regular
    file it replaces, else takes the one the umask gives a new file; the
    temporary file, named `.<name>.*`, is removed when anything fails.
    """
    mode = replaced_mode(path)
    fd, name = tempfile.mkstemp(prefix=f".{path.name}.", dir=path.parent)
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as tmp:
            tmp.write(body)
        Path(name).chmod(mode)
        Path(name).replace(path)
    except BaseException:
        Path(name).unlink(missing_ok=True)
        raise


def replaced_mode(path: Path) -> int:
    """Return the regular file's permission bits, else 0o666 under the umask."""
    try:
        st = os.lstat(path)
    except FileNotFoundError:
        st = None
    if st is not None and stat.S_ISREG(st.st_mode):
        return stat.S_IMODE(st.st_mode)
    umask = os.umask(0)
    os.umask(umask)
    return 0o666 & ~umask
