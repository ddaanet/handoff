"""Tests for scripts/checkpoint.py (handoff-checkpoint) — what may sit at the
root names `TASK.md` and `TODO.md`, and how a write lands on them.

A symlink or a directory at either name is refused naming the field, exit 2,
nothing written; so is a root file that cannot be read or decoded where the call
has to read it. A write goes through a sibling temporary file and `os.replace`,
which swaps a link at the name rather than writing through it, and keeps an
existing file's mode. The shared helpers are in tests/conftest.py.
"""

import os
import subprocess
from pathlib import Path

import pytest
from conftest import (
    frame_payload,
    make_repo,
    run_checkpoint,
    task_clear,
    todo_clear,
    todo_edit,
    todo_keep,
)

pytestmark = pytest.mark.usefixtures("_session_id")

NOT_ROOT = pytest.mark.skipif(
    os.geteuid() == 0, reason="root ignores file modes, so no read fails"
)
TARGET_BODY = "## Remaining\n\n- the link target's own item\n"
TASK_WRITTEN = "## Current task\n\nwritten task prose\n"
TODO_WRITTEN = "## Remaining\n\n- written item\n"
SENTINEL_REL = ".claude/autodrive"

# Each case: the root name, and the task and todo of a call that reaches it.
# The other half is a plain write, so a refusal is the whole call's.
REACHING = {
    "task_content": ("TASK.md", TASK_WRITTEN, todo_keep()),
    "task_clear": ("TASK.md", task_clear(), todo_keep()),
    "todo_content": (
        "TODO.md",
        TASK_WRITTEN,
        TODO_WRITTEN,
    ),
    "todo_edit": (
        "TODO.md",
        TASK_WRITTEN,
        todo_edit("- the link target's own item", "- edited"),
    ),
    "todo_clear": ("TODO.md", TASK_WRITTEN, todo_clear()),
    "todo_keep": ("TODO.md", TASK_WRITTEN, todo_keep()),
}


def assert_refused(
    result: subprocess.CompletedProcess[str], field: str, what: str
) -> None:
    """Exit 2 through lib.err naming the field, and no traceback."""
    assert result.returncode == 2, result.stderr
    assert "Traceback" not in result.stderr
    assert result.stderr.startswith(f"handoff-checkpoint: {field}"), result.stderr
    assert what in result.stderr.lower(), result.stderr


# --- a symlink at a root name ---


@pytest.mark.parametrize("relative", [True, False], ids=["relative", "absolute"])
@pytest.mark.parametrize("case", list(REACHING))
def test_a_symlinked_root_file_is_refused_and_its_target_is_untouched(
    tmp_path: Path, case: str, *, relative: bool
) -> None:
    """The target's bytes are asserted first, so a run that writes through the
    link reds there, and one that swaps the link for a file reds on the exit
    code.

    Its positive is every write row in test_checkpoint_writes.py, the same calls
    over a regular file or none.
    """
    rel, task, todo = REACHING[case]
    repo = make_repo(tmp_path)
    target = repo / "notes" / "elsewhere.md"
    target.parent.mkdir()
    target.write_text(TARGET_BODY)
    link = repo / rel
    link.symlink_to(os.path.relpath(target, repo) if relative else target)
    result = run_checkpoint(repo, frame_payload(task, todo))
    assert target.read_text() == TARGET_BODY
    assert_refused(result, rel[:4].lower(), "symbolic link")
    assert link.is_symlink()
    assert not (repo / SENTINEL_REL).exists()
    other = "TODO.md" if rel == "TASK.md" else "TASK.md"
    assert not (repo / other).exists()


@pytest.mark.parametrize("rel", ["TASK.md", "TODO.md"])
def test_a_dangling_symlinked_root_file_is_refused_and_creates_nothing(
    tmp_path: Path, rel: str
) -> None:
    """Writing through a dangling link would create its target."""
    repo = make_repo(tmp_path)
    (repo / rel).symlink_to("nowhere.md")
    payload = frame_payload(TASK_WRITTEN, TODO_WRITTEN)
    result = run_checkpoint(repo, payload)
    assert not (repo / "nowhere.md").exists()
    assert_refused(result, rel[:4].lower(), "symbolic link")


# --- a directory at a root name ---


@pytest.mark.parametrize("case", list(REACHING))
def test_a_directory_at_the_root_name_is_refused_naming_the_field(
    tmp_path: Path, case: str
) -> None:
    """The plan used to reach the write or the unlink, which raised on the
    directory.

    Its positive is the same calls over a regular file.
    """
    rel, task, todo = REACHING[case]
    repo = make_repo(tmp_path)
    (repo / rel).mkdir()
    result = run_checkpoint(repo, frame_payload(task, todo))
    assert_refused(result, rel[:4].lower(), "directory")
    assert (repo / rel).is_dir()
    assert not (repo / SENTINEL_REL).exists()


# --- a root file the edit cannot read ---


def test_a_todo_that_is_not_utf8_is_refused_on_edit_naming_the_field(
    tmp_path: Path,
) -> None:
    repo = make_repo(tmp_path)
    raw = b"## Remaining\n\n- caf\xe9 item\n"
    (repo / "TODO.md").write_bytes(raw)
    payload = frame_payload(TASK_WRITTEN, todo_edit("item", "x"))
    result = run_checkpoint(repo, payload)
    assert_refused(result, "todo", "utf-8")
    assert (repo / "TODO.md").read_bytes() == raw
    assert not (repo / "TASK.md").exists()


@NOT_ROOT
def test_a_todo_that_cannot_be_read_is_refused_on_edit_naming_the_field(
    tmp_path: Path,
) -> None:
    repo = make_repo(tmp_path)
    (repo / "TODO.md").write_text(TODO_WRITTEN)
    (repo / "TODO.md").chmod(0o000)
    try:
        payload = frame_payload(TASK_WRITTEN, todo_edit("item", "x"))
        result = run_checkpoint(repo, payload)
        assert_refused(result, "todo", "cannot be read")
        assert not (repo / "TASK.md").exists()
    finally:
        (repo / "TODO.md").chmod(0o644)
    assert (repo / "TODO.md").read_text() == TODO_WRITTEN


# --- a root file the call does not read stays unread ---


@NOT_ROOT
def test_root_files_that_cannot_be_read_stay_unread_by_clear(tmp_path: Path) -> None:
    """`clear` only replaces, so a mode 000 file is no reason to fail (FR4)."""
    repo = make_repo(tmp_path)
    (repo / "TASK.md").write_text(TASK_WRITTEN)
    (repo / "TODO.md").write_text(TODO_WRITTEN)
    (repo / "TASK.md").chmod(0o000)
    (repo / "TODO.md").chmod(0o000)
    result = run_checkpoint(repo, frame_payload(task_clear(), todo_clear()))
    assert result.returncode == 0, result.stderr
    # The write keeps the replaced file's mode, so read it back after a chmod.
    for name in ("TASK.md", "TODO.md"):
        (repo / name).chmod(0o644)
    assert (repo / "TASK.md").read_text() == "# No current task\n"
    assert (repo / "TODO.md").read_text() == "# Empty todo list\n"


@NOT_ROOT
def test_keep_refuses_a_todo_it_cannot_read(tmp_path: Path) -> None:
    """`keep` reads the list to check its entries (FR14), so a mode 000 file is
    refused like any root file the call has to read, with nothing written."""
    repo = make_repo(tmp_path)
    (repo / "TASK.md").write_text(TASK_WRITTEN)
    (repo / "TODO.md").write_text(TODO_WRITTEN)
    (repo / "TODO.md").chmod(0o000)
    try:
        result = run_checkpoint(repo, frame_payload(task_clear(), todo_keep()))
        assert_refused(result, "TODO.md", "cannot be read")
        assert (repo / "TASK.md").read_text() == TASK_WRITTEN
    finally:
        (repo / "TODO.md").chmod(0o644)
    assert (repo / "TODO.md").read_text() == TODO_WRITTEN


# --- the write keeps the file's mode ---


@pytest.mark.parametrize("mode", [0o640, 0o755])
def test_a_write_keeps_an_existing_files_mode(tmp_path: Path, mode: int) -> None:
    """A sibling temporary file is created 0600; the write carries the old mode
    over rather than leaving that one behind."""
    repo = make_repo(tmp_path)
    for rel in ("TASK.md", "TODO.md"):
        (repo / rel).write_text("stale\n")
        (repo / rel).chmod(mode)
    payload = frame_payload(TASK_WRITTEN, TODO_WRITTEN)
    result = run_checkpoint(repo, payload)
    assert result.returncode == 0, result.stderr
    for rel, body in (("TASK.md", TASK_WRITTEN), ("TODO.md", TODO_WRITTEN)):
        assert (repo / rel).read_text() == body
        assert (repo / rel).stat().st_mode & 0o7777 == mode


def test_a_new_file_takes_the_umask_mode_and_no_temporary_is_left(
    tmp_path: Path,
) -> None:
    repo = make_repo(tmp_path)
    umask = os.umask(0o027)
    try:
        payload = frame_payload(TASK_WRITTEN, TODO_WRITTEN)
        result = run_checkpoint(repo, payload)
    finally:
        os.umask(umask)
    assert result.returncode == 0, result.stderr
    for rel in ("TASK.md", "TODO.md"):
        assert (repo / rel).stat().st_mode & 0o7777 == 0o640
    assert sorted(p.name for p in repo.iterdir() if p.name.startswith(".T")) == []


# --- a symlink at the sentinel ---


def test_a_symlinked_sentinel_is_replaced_and_its_target_is_untouched(
    tmp_path: Path,
) -> None:
    """The sentinel is written by a rename over the name, so a link there is
    swapped for the new file rather than written through; the target keeps its
    bytes."""
    repo = make_repo(tmp_path)
    target = tmp_path / "linked-target"
    target.write_text(TARGET_BODY)
    (repo / SENTINEL_REL).symlink_to(target)
    result = run_checkpoint(repo, frame_payload(TASK_WRITTEN, TODO_WRITTEN))
    assert target.read_text() == TARGET_BODY
    assert result.returncode == 0, result.stderr
    sentinel = repo / SENTINEL_REL
    assert not sentinel.is_symlink()
    assert sentinel.read_text() == "armed sess-checkpoint\nrename\nT\n"


def test_a_dangling_symlinked_sentinel_creates_nothing_through_it(
    tmp_path: Path,
) -> None:
    """Writing through a dangling link would create its target; no temporary
    file is left beside the sentinel either."""
    repo = make_repo(tmp_path)
    target = tmp_path / "nowhere"
    (repo / SENTINEL_REL).symlink_to(target)
    result = run_checkpoint(repo, frame_payload(TASK_WRITTEN, TODO_WRITTEN))
    assert not target.exists()
    assert result.returncode == 0, result.stderr
    assert not (repo / SENTINEL_REL).is_symlink()
    # The lock is on the directory: a sentinel write leaves no other entry.
    assert sorted(p.name for p in (repo / ".claude").iterdir()) == ["autodrive"]
