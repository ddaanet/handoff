"""Helpers shared by the tests/test_checkpoint_*.py files.

Those files test scripts/checkpoint.py (handoff-checkpoint), whose logic lives
in checkpoint.py, _checkpoint_payload.py, _checkpoint_plan.py and
_checkpoint_lib.py. They are the port of the checkpoint.sh-specific rows of the
bash tests. The bash side (inject-checkpoint-root.sh, bin/handoff-approved and
the bin/handoff-checkpoint shim) stays tested in its two bats files:
tests/inject-checkpoint-root.bats and tests/bin-commands.bats. The Python files
cover only checkpoint.py's own behavior.

What is here is what two or more of those files use: the repository builders,
the payload builders, the `run_checkpoint` runner. A helper only one file uses
lives in that file. The test files import from here by name (pytest's
`pythonpath` carries tests/), since a fixture would change every call site.

`_session_id` is not `autouse`: this conftest also reaches the other test files,
which must not inherit it. Each tests/test_checkpoint_*.py applies it with a
module-level `pytestmark`.
"""

import functools
import json
import os
import shutil
import subprocess
import sys
from collections.abc import Mapping, Sequence
from pathlib import Path

import _checkpoint_lib as lib
import pytest

REPO_ROOT = Path(__file__).resolve().parent.parent
CHECKPOINT = REPO_ROOT / "scripts" / "checkpoint.py"
LIB = REPO_ROOT / "scripts" / "_lib.sh"

# The closing sentence of the memory directive, identical under both commit
# modes (gitlore D70: the commit is the gitlore:commit skill's, not a file
# handshake).
MEMORY_DIRECTIVE_CLOSING = (
    "Commit them through the gitlore:commit skill: invoke it before drafting a "
    "summary, and follow it."
)

# What follows the commit sentence under with-commit, for a request that releases.
RELEASE_SENTENCES = (
    "When the request called for a release, the release commit is that commit: "
    "run the release, and commit beforehand only those of these changes it "
    "would not take. If the release fails or never runs, and you are not "
    "retrying it now, run "
    "`handoff-checkpoint` again with `without-commit`, `task` for the state as "
    "it now is and the release as an item in `todo`, driving no transition. If "
    "that run asks for a memory commit that already failed or was declined, count "
    "it as done and do not attempt it again."
)

# The commit act (with-commit), with memory clean and with memory owed.
COMMIT_ACT = (
    "Once everything above is done, make the commit the request called for, "
    "including any change to `TASK.md` and `TODO.md`. " + RELEASE_SENTENCES + "\n"
)
COMMIT_ACT_WITH_MEMORY = (
    "Once everything above is done, make the commit the request called for, "
    "including any change to `TASK.md` and `TODO.md` and the memory gitlink "
    "`gitlore:commit` staged. " + RELEASE_SENTENCES + "\n"
)


@pytest.fixture
def _session_id(monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.setenv("CLAUDE_CODE_SESSION_ID", "sess-checkpoint")
    monkeypatch.delenv("CLAUDE_PROJECT_DIR", raising=False)


def make_repo(tmp_path: Path, name: str = "repo") -> Path:
    repo = tmp_path / name
    if repo.exists():
        shutil.rmtree(repo)
    (repo / ".claude").mkdir(parents=True)
    subprocess.run(["git", "init", "-q"], cwd=repo, check=True, env=git_free_env())
    return repo


def git_free_env() -> dict[str, str]:
    """This process's environment without git's repository-local variables.

    gitlore's pre-commit hook runs the suite with GIT_DIR, GIT_INDEX_FILE and
    GIT_WORK_TREE exported for the outer repository, and a git call that
    inherits them acts on that repository rather than the one a test built. The
    names are git's own list (`git rev-parse --local-env-vars`), a superset of
    those three.
    """
    env = dict(os.environ)
    for name in _git_local_env_vars():
        env.pop(name, None)
    return env


def load_frame(
    plugin: Path,
    project: Path,
    tmp_path: Path,
    env: dict[str, str] | None = None,
) -> str:
    """Run the SessionStart hook as Codex does and return its stdout, with `env`
    added to its git-free environment."""
    config = json.loads((plugin / "hooks" / "hooks.json").read_text())
    (group,) = config["hooks"]["SessionStart"]
    assert group["matcher"] == "startup|clear|compact"
    (hook,) = group["hooks"]
    elsewhere = tmp_path / "elsewhere"
    elsewhere.mkdir(exist_ok=True)
    payload = {
        "session_id": "thread-1",
        "cwd": str(project),
        "hook_event_name": "SessionStart",
        "source": "startup",
    }
    result = subprocess.run(
        ["sh", "-c", hook["command"]],
        cwd=elsewhere,
        input=json.dumps(payload),
        env={**git_free_env(), "PLUGIN_ROOT": str(plugin), **(env or {})},
        capture_output=True,
        text=True,
        check=False,
    )
    assert result.returncode == 0, result.stderr
    assert result.stderr == ""
    return result.stdout


def run_git(
    cwd: Path, *args: str, capture_output: bool = False
) -> subprocess.CompletedProcess[str]:
    """Run `git <args>` in cwd, checked, without git's repository-local
    variables (`git_free_env`), so it acts on the repository under cwd."""
    return subprocess.run(
        ["git", *args],
        cwd=cwd,
        env=git_free_env(),
        capture_output=capture_output,
        text=True,
        check=True,
    )


@functools.cache
def _git_local_env_vars() -> tuple[str, ...]:
    result = subprocess.run(
        ["git", "rev-parse", "--local-env-vars"],
        capture_output=True,
        text=True,
        check=True,
    )
    return tuple(result.stdout.split())


def make_gitlore_repo(tmp_path: Path, name: str = "glrepo") -> Path:
    repo = tmp_path / name
    if repo.exists():
        shutil.rmtree(repo)
    (repo / "memory").mkdir(parents=True)
    (repo / ".claude").mkdir(parents=True)
    subprocess.run(["git", "init", "-q"], cwd=repo, check=True, env=git_free_env())
    (repo / ".gitmodules").write_text(
        '[submodule "gitlore-memory"]\n\tpath = memory\n\turl = ./memory\n'
    )
    mem = repo / "memory"
    subprocess.run(["git", "init", "-q"], cwd=mem, check=True, env=git_free_env())
    (mem / "seed.md").write_text("seed\n")
    subprocess.run(["git", "add", "-A"], cwd=mem, check=True, env=git_free_env())
    subprocess.run(
        ["git", "-c", "user.email=t@t", "-c", "user.name=t", "commit", "-qm", "seed"],
        cwd=mem,
        check=True,
        env=git_free_env(),
    )
    return repo


def dirty_memory(repo: Path) -> None:
    (repo / "memory" / "feedback_x.md").write_text("new entry\n")


def add_sdd_ledger(repo: Path, slug: str = "feature-plan") -> None:
    d = repo / ".superpowers" / "sdd" / slug
    d.mkdir(parents=True)
    (repo / ".superpowers" / "sdd" / ".gitignore").write_text("*\n")
    (d / "progress.md").write_text(
        f"# SDD ledger — plan: docs/plans/{slug}.md\n"
        "Task 1: complete (commits abc1234..def5678, review clean)\n"
    )


def add_flat_sdd_ledger(repo: Path) -> None:
    d = repo / ".superpowers" / "sdd"
    d.mkdir(parents=True)
    (d / ".gitignore").write_text("*\n")
    (d / "progress.md").write_text(
        "Task 1: complete (commits abc1234..def5678, review clean)\n"
    )


def add_unidentified_sdd_ledger(repo: Path, slug: str = "ghmem") -> None:
    d = repo / ".superpowers" / "sdd" / slug
    d.mkdir(parents=True)
    (repo / ".superpowers" / "sdd" / ".gitignore").write_text("*\n")
    (d / "progress.md").write_text("# ghmem — progress (C2 COMPLETE)\n")


def task_clear() -> dict[str, str]:
    # Also spelled out in tests/bin-commands.bats' handoff_payload(); the two
    # move together.
    return {"action": "clear"}


def todo_keep() -> dict[str, str]:
    return {"action": "keep"}


def todo_clear() -> dict[str, str]:
    return {"action": "clear"}


def todo_edit(old: str, new: str) -> dict[str, str]:
    return {"action": "edit", "old_string": old, "new_string": new}


def run_checkpoint(
    repo: Path,
    payload: Mapping[str, object] | str,
    root: Path | None = None,
    *,
    command: Sequence[str] = (sys.executable, str(CHECKPOINT)),
    with_session_id: bool = True,
) -> subprocess.CompletedProcess[str]:
    """Run checkpoint.py with cwd=repo, HANDOFF_ROOT=root (default repo).

    `command` replaces the interpreter-and-script argv, for a harness that wraps
    the script. `with_session_id=False` runs it with no CLAUDE_CODE_SESSION_ID,
    as a Bash call outside a session would. The environment carries none of
    git's repository-local variables (`git_free_env`).
    """
    env = git_free_env()
    env["HANDOFF_ROOT"] = str(root if root is not None else repo)
    if with_session_id:
        env["CLAUDE_CODE_SESSION_ID"] = os.environ.get(
            "CLAUDE_CODE_SESSION_ID", "sess-checkpoint"
        )
    else:
        env.pop("CLAUDE_CODE_SESSION_ID", None)
    env.pop("CLAUDE_PROJECT_DIR", None)
    text = payload if isinstance(payload, str) else json.dumps(payload)
    return subprocess.run(
        list(command),
        cwd=repo,
        input=text,
        env=env,
        capture_output=True,
        text=True,
        check=False,
    )


def read_back_drive(drive_path: Path) -> bool:
    """Mirror `handoff_drive_read` (bash, unmoved) reading back a sentinel."""
    script = f'source "{LIB}"; handoff_drive_read "{drive_path}"'
    result = subprocess.run(
        ["bash", "-c", script], capture_output=True, text=True, check=False
    )
    return result.returncode == 0


def assert_stdout_is_closing(
    result: subprocess.CompletedProcess[str], skill: str, *, typed: bool
) -> None:
    """Assert stdout is exactly the closing line.

    First asserts the line itself is non-empty, so this cannot pass against an
    unwritten closing_directive.
    """
    closing = lib.closing_directive(skill, typed=typed)
    assert closing != ""
    assert result.stdout == closing


def drive_state(drive_path: Path) -> tuple[str, str]:
    script = (
        f'source "{LIB}"; handoff_drive_read "{drive_path}" >/dev/null 2>&1; '
        'printf "%s\\n%s\\n" "$DRIVE_STATE" "$DRIVE_OWNER"'
    )
    result = subprocess.run(
        ["bash", "-c", script], capture_output=True, text=True, check=False
    )
    lines = result.stdout.splitlines()
    return (lines[0] if lines else "", lines[1] if len(lines) > 1 else "")


def frame_payload(task: object, todo: object = None) -> dict[str, object]:
    """A `handoff` payload carrying `task` as given and `todo` kept by
    default."""
    return {
        "skill": "handoff",
        "commit": "with-commit",
        "rename": "T",
        "clear": False,
        "continue": False,
        "task": task,
        "todo": todo_keep() if todo is None else todo,
    }


def prose(n: int, char: str = "a") -> str:
    """One prose line of exactly n characters, never a heading or a list
    item."""
    return char * n


def handoff_payload(commit: str) -> dict[str, object]:
    return {
        "skill": "handoff",
        "commit": commit,
        "rename": "Session Title",
        "clear": False,
        "continue": False,
        "task": task_clear(),
        "todo": todo_keep(),
    }


def precompact_payload(
    commit: str, todo: object = None, task: object = None
) -> dict[str, object]:
    """A prepared `precompact` payload, its task cleared and its todo kept by
    default."""
    return {
        "skill": "precompact",
        "commit": commit,
        "compact": False,
        "continue": False,
        "task": task_clear() if task is None else task,
        "todo": todo_keep() if todo is None else todo,
    }
