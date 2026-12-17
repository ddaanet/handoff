"""The Codex SessionStart loader from a session inside a git submodule.

The port checkpoint refuses a cwd inside a submodule, so the frame of such a
session is the nearest one outside every submodule: the walk resumes at the
mount point's directory in the superproject, not at the superproject's toplevel.
The superproject lookup is a git call, which must run none of the repository's
configured commands. The build, the hook run and the submodule helper are
`test_codex_port`'s.
"""

from __future__ import annotations

import os
import shutil
from pathlib import Path

import conftest
import pytest
import test_codex_port as port


@pytest.fixture
def plugin(tmp_path: Path) -> Path:
    """A build with the committed hook files beside its generated module."""
    built = port.build(tmp_path / "out")
    for name in port.HOOK_FILES:
        shutil.copy2(port.CODEX / "hooks" / name, built / "hooks" / name)
    return built


@pytest.fixture
def project(tmp_path: Path) -> Path:
    """The superproject, a git repository."""
    root = tmp_path / "project dir"
    root.mkdir()
    conftest.run_git(root, "init", "-q")
    return root


@pytest.mark.parametrize("depth", [1, 2])
def test_a_frame_between_the_superproject_and_the_mount_point_wins(
    plugin: Path, project: Path, tmp_path: Path, depth: int
) -> None:
    """A project root in a superproject subdirectory holding a submodule is the
    nearest frame for a session in that submodule, at any depth; a file inside
    an outer submodule, on the way up from an inner one, is never read."""
    leaf = tmp_path / "leaf"
    leaf.mkdir()
    if depth == 2:
        inner = tmp_path / "inner"
        inner.mkdir()
        port.add_submodule(leaf, inner, "lib/inner mod")
    mounted = port.add_submodule(project, leaf, "pkg/sub mod")
    cwd = mounted
    if depth == 2:
        conftest.run_git(mounted, *port.ALLOW, "submodule", "update", "-q", "--init")
        (mounted / "lib" / "TODO.md").write_text("## Remaining\n\n- OUTER MOD\n")
        cwd = mounted / "lib" / "inner mod"
    (cwd / "TODO.md").write_text("## Remaining\n\n- SUBMODULE TODO\n")
    (project / "TASK.md").write_text("## Current task\n\nThe toplevel's.\n")
    (project / "pkg" / "TODO.md").write_text(port.TODO + "\n")
    below = cwd / "below"
    below.mkdir()
    rest = port.context(conftest.load_frame(plugin, below, tmp_path))
    assert rest == f"\n{port.TODO}\n\nNo task frame.\n"


def test_the_superproject_lookup_runs_no_configured_fsmonitor(
    plugin: Path, project: Path, tmp_path: Path
) -> None:
    """A repository's `core.fsmonitor` is a command git runs; the hook, which
    fires on a repository it has not vetted, must not run it."""
    leaf = tmp_path / "leaf"
    leaf.mkdir()
    mounted = port.add_submodule(project, leaf, "sub mod")
    (project / "TODO.md").write_text(port.TODO + "\n")
    marker = tmp_path / "fsmonitor ran"
    monitor = tmp_path / "monitor.sh"
    monitor.write_text(f"#!/bin/sh\ntouch '{marker}'\n")
    monitor.chmod(0o755)
    conftest.run_git(project, "config", "core.fsmonitor", str(monitor))
    rest = port.context(conftest.load_frame(plugin, mounted, tmp_path))
    assert rest == f"\n{port.TODO}\n\nNo task frame.\n"
    assert not marker.exists()


def test_the_superproject_lookup_ignores_inherited_repository_variables(
    plugin: Path, project: Path, tmp_path: Path
) -> None:
    """Codex launched from a git hook inherits `GIT_DIR` and `GIT_WORK_TREE` for
    the superproject; git run with them would not see the submodule."""
    leaf = tmp_path / "leaf"
    leaf.mkdir()
    mounted = port.add_submodule(project, leaf, "sub mod")
    (project / "TODO.md").write_text(port.TODO + "\n")
    inherited = {
        "GIT_DIR": str(project / ".git"),
        "GIT_WORK_TREE": str(project),
    }
    rest = port.context(conftest.load_frame(plugin, mounted, tmp_path, inherited))
    assert rest == f"\n{port.TODO}\n\nNo task frame.\n"


def test_the_superproject_lookup_forbids_lazy_fetch(
    plugin: Path, project: Path, tmp_path: Path
) -> None:
    """A missing tree in an unvetted superproject must not be lazily fetched
    through its promisor remote's `uploadpack` command: git sees
    `GIT_NO_LAZY_FETCH=1`, seen here through a `git` ahead on PATH."""
    leaf = tmp_path / "leaf"
    leaf.mkdir()
    mounted = port.add_submodule(project, leaf, "sub mod")
    seen = tmp_path / "lazy fetch flag"
    real = shutil.which("git")
    shim_dir = tmp_path / "shim"
    shim_dir.mkdir()
    shim = shim_dir / "git"
    shim.write_text(
        f"#!/bin/sh\necho \"$GIT_NO_LAZY_FETCH\" >> '{seen}'\nexec '{real}' \"$@\"\n"
    )
    shim.chmod(0o755)
    path = f"{shim_dir}{os.pathsep}{os.environ['PATH']}"
    conftest.load_frame(plugin, mounted, tmp_path, {"PATH": path})
    flags = seen.read_text().split()
    assert flags
    assert set(flags) == {"1"}


def _symlink_project(project: Path, tmp_path: Path) -> Path:
    """The superproject with submodule `sub` mounted; return the mount."""
    leaf = tmp_path / "leaf"
    leaf.mkdir()
    mounted = port.add_submodule(project, leaf, "sub")
    (project / "TODO.md").write_text(port.TODO + "\n")
    (mounted / "deep").mkdir()
    return mounted


@pytest.mark.parametrize("target", ["sub/deep", "sub"])
def test_a_symlinked_cwd_gets_the_nearest_physical_frame(
    plugin: Path, project: Path, tmp_path: Path, target: str
) -> None:
    """An alias to a directory in or at a submodule's mount, with a competing
    `TASK.md` beside the alias, is judged by where it points."""
    _symlink_project(project, tmp_path)
    alias_dir = project / "aliases"
    alias_dir.mkdir()
    (alias_dir / "TASK.md").write_text("## Current task\n\nThe alias's.\n")
    alias = alias_dir / "shortcut"
    alias.symlink_to(project / target)
    rest = port.context(conftest.load_frame(plugin, alias, tmp_path))
    assert rest == f"\n{port.TODO}\n\nNo task frame.\n"
