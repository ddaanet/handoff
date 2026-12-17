"""The Codex SessionStart loader from a session inside a git submodule.

The port checkpoint refuses a cwd inside a submodule, so the frame of such a
session is the nearest one outside every submodule: the walk resumes at the
mount point's directory in the superproject, not at the superproject's toplevel.
The superproject lookup is a git call, which must run none of the repository's
configured commands. The build, the hook run and the submodule helper are
`test_codex_port`'s.
"""

from __future__ import annotations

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
