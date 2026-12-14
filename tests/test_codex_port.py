"""The Codex tree: the build's output, and the SessionStart frame loader.

`scripts/build_codex.py` generates the Codex skills and the hook's library into
an output root; every test builds into a temp directory, never into the working
tree, whose generated files are gitignored and may be stale. The loader runs
from such a build, as Codex runs it: the command read from `hooks/hooks.json`
under `sh`, `PLUGIN_ROOT` set, the payload on stdin and the process cwd away
from the payload's `cwd`.
"""

from __future__ import annotations

import importlib.util
import json
import os
import re
import shutil
import subprocess
import sys
from pathlib import Path
from types import ModuleType

import conftest
import pytest

REPO = Path(__file__).resolve().parent.parent
CODEX = REPO / "codex-plugin"
PORT = REPO / "agent-plugin"
BUILD = REPO / "scripts" / "build_codex.py"
SKILLS = tuple(sorted(p.parent.name for p in (PORT / "skills").glob("*/SKILL.md")))
CHECKPOINT_SKILLS = tuple(
    sorted(p.parent.name for p in (PORT / "skills").glob("*/checkpoint.py"))
)
MODULES = tuple(sorted(p.name for p in (PORT / "scripts").glob("*.py")))
HOST = "_checkpoint_host.py"
# The committed hook files a build sits beside in the shipped tree.
HOOK_FILES = ("hooks.json", "load_frame.py")

TASK = "## Current task\n\nPort the handoff plugin to Codex."
TODO = "## Open decisions\n\n- None left.\n\n## Remaining\n\n- Run the gates."
HEADER = re.compile(r"# Task — \d{4}-\d\d-\d\d \d\d:\d\d:\d\d [+-]\d{4}")


def build(out: Path) -> Path:
    """Run the build into `out` and return the Codex tree it wrote."""
    result = subprocess.run(
        [sys.executable, str(BUILD), str(out)],
        cwd=REPO,
        capture_output=True,
        text=True,
        check=False,
    )
    assert result.returncode == 0, result.stderr
    return out / "codex-plugin"


@pytest.fixture
def built(tmp_path: Path) -> Path:
    """A build into a temp root that held stale `__pycache__` directories."""
    out = tmp_path / "out"
    for stale in ("hooks", "skills/handoff"):
        cache = out / "codex-plugin" / stale / "__pycache__"
        cache.mkdir(parents=True)
        (cache / "stale.cpython-313.pyc").write_bytes(b"\0")
    return build(out)


def test_the_build_yields_the_skills_and_the_hook_module(built: Path) -> None:
    assert SKILLS
    generated = tuple(sorted(p.name for p in (built / "skills").iterdir()))
    assert generated == SKILLS
    for skill in SKILLS:
        assert (built / "skills" / skill / "SKILL.md").read_bytes() == (
            PORT / "skills" / skill / "SKILL.md"
        ).read_bytes(), skill
    assert (built / "hooks" / "_checkpoint_lib.py").is_file()
    assert not list(built.rglob("__pycache__"))


def test_the_generated_modules_are_the_shared_ones_but_the_host(built: Path) -> None:
    """Each checkpoint skill holds the port's modules, `_checkpoint_host.py`
    being the Codex one; a skill without a checkpoint holds its SKILL.md alone;
    the hook's library is the Claude loader's."""
    assert CHECKPOINT_SKILLS == ("autoname", "handoff", "precompact")
    assert HOST in MODULES
    for skill in SKILLS:
        assert (built / "skills" / skill).is_dir(), skill
        names = tuple(sorted(p.name for p in (built / "skills" / skill).iterdir()))
        if skill not in CHECKPOINT_SKILLS:
            assert names == ("SKILL.md",), skill
            continue
        assert names == tuple(sorted((*MODULES, "SKILL.md"))), skill
        for module in MODULES:
            source = CODEX / HOST if module == HOST else PORT / "scripts" / module
            assert (built / "skills" / skill / module).read_bytes() == (
                source.read_bytes()
            ), f"skills/{skill}/{module}"
    assert (built / "hooks" / "_checkpoint_lib.py").read_bytes() == (
        REPO / "scripts" / "_checkpoint_lib.py"
    ).read_bytes()


def test_precompact_from_the_build_ends_on_the_bare_compact(
    built: Path, tmp_path: Path
) -> None:
    project = conftest.make_repo(tmp_path)
    assert (built / "skills/precompact/checkpoint.py").is_file()
    result = conftest.run_checkpoint(
        project,
        {
            "skill": "precompact",
            "commit": "without-commit",
            "task": TASK,
            "todo": {"action": "keep"},
        },
        command=(sys.executable, str(built / "skills/precompact/checkpoint.py")),
        with_session_id=False,
    )
    assert result.returncode == 0, result.stderr
    assert result.stdout == (
        "Once everything above is done, end on one line, the command the user"
        " types to compact:\n`/compact`\n"
    )


ESCALATION = (
    "The commit writes the project .git, which your sandbox mounts read-only,"
    " so run it with escalated permissions."
)


def test_the_memory_directive_and_the_commit_act_ask_for_escalation(
    built: Path, tmp_path: Path
) -> None:
    """Under Codex both commit-making directives carry the escalation
    sentence right after their commit instruction: the memory directive after
    its gitlore:commit instruction, the commit act after its first sentence,
    before the release and re-run sentences it must not attach to."""
    project = conftest.make_gitlore_repo(tmp_path)
    conftest.dirty_memory(project)
    result = conftest.run_checkpoint(
        project,
        {
            "skill": "handoff",
            "commit": "with-commit",
            "rename": "Some Title",
            "task": TASK,
            "todo": TODO,
        },
        command=(sys.executable, str(built / "skills/handoff/checkpoint.py")),
        with_session_id=False,
    )
    assert result.returncode == 0, result.stderr
    out = result.stdout
    assert out.count(ESCALATION) == 2
    assert f"drafting a summary, and follow it. {ESCALATION}\n" in out
    assert (
        "and the memory gitlink `gitlore:commit` staged. "
        f"{ESCALATION} When the request called for a release" in out
    )
    assert out.index(ESCALATION) < out.index("make the commit the request")
    assert f"attempt it again. {ESCALATION}" not in out


def test_the_commit_act_alone_asks_for_escalation(built: Path, tmp_path: Path) -> None:
    """With no memory owed, the with-commit act still carries the sentence."""
    project = conftest.make_repo(tmp_path)
    result = conftest.run_checkpoint(
        project,
        {
            "skill": "precompact",
            "commit": "with-commit",
            "task": TASK,
            "todo": {"action": "keep"},
        },
        command=(sys.executable, str(built / "skills/precompact/checkpoint.py")),
        with_session_id=False,
    )
    assert result.returncode == 0, result.stderr
    assert result.stdout.count(ESCALATION) == 1
    assert (
        f"and `TODO.md`. {ESCALATION} When the request called for a release"
        in result.stdout
    )
    assert f"attempt it again. {ESCALATION}" not in result.stdout


@pytest.fixture
def plugin(built: Path) -> Path:
    """The build with the committed hook files beside its generated module."""
    for name in HOOK_FILES:
        shutil.copy2(CODEX / "hooks" / name, built / "hooks" / name)
    return built


@pytest.fixture
def project(tmp_path: Path) -> Path:
    """The session cwd the payload names."""
    root = tmp_path / "project dir"
    root.mkdir()
    return root


def load_frame(plugin: Path, project: Path, tmp_path: Path) -> str:
    """Run the SessionStart hook as Codex does and return its stdout."""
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
        env={**conftest.git_free_env(), "PLUGIN_ROOT": str(plugin)},
        capture_output=True,
        text=True,
        check=False,
    )
    assert result.returncode == 0, result.stderr
    assert result.stderr == ""
    return result.stdout


def context(stdout: str) -> str:
    """The additionalContext of a SessionStart output, its header checked."""
    assert stdout, "the hook printed nothing"
    output = json.loads(stdout)
    assert set(output) == {"hookSpecificOutput"}
    specific = output["hookSpecificOutput"]
    assert specific["hookEventName"] == "SessionStart"
    text: str = specific["additionalContext"]
    header, _, rest = text.partition("\n")
    assert HEADER.fullmatch(header), header
    return rest


def test_the_frame_holds_both_files(
    plugin: Path, project: Path, tmp_path: Path
) -> None:
    """Each file inlined under the header, its trailing newlines dropped."""
    (project / "TASK.md").write_text(TASK + "\n\n")
    (project / "TODO.md").write_text(TODO + "\n")
    rest = context(load_frame(plugin, project, tmp_path))
    assert rest == f"\n{TASK}\n\n{TODO}\n"


def test_the_frame_names_a_missing_todo(
    plugin: Path, project: Path, tmp_path: Path
) -> None:
    (project / "TASK.md").write_text(TASK + "\n")
    rest = context(load_frame(plugin, project, tmp_path))
    assert rest == f"\n{TASK}\n\nNo todo.\n"


def test_the_frame_names_a_missing_task(
    plugin: Path, project: Path, tmp_path: Path
) -> None:
    """A task file of headings alone has no body and counts as missing."""
    (project / "TASK.md").write_text("## Current task\n\n")
    (project / "TODO.md").write_text(TODO + "\n")
    rest = context(load_frame(plugin, project, tmp_path))
    assert rest == f"\n{TODO}\n\nNo task frame.\n"


def test_neither_file_with_a_body_prints_nothing(
    plugin: Path, project: Path, tmp_path: Path
) -> None:
    (project / "TODO.md").write_text("## Open decisions\n\n## Remaining\n")
    assert load_frame(plugin, project, tmp_path) == ""


@pytest.mark.parametrize("linked", ["TASK.md", "TODO.md"])
def test_a_symlinked_file_is_absent(
    plugin: Path, project: Path, tmp_path: Path, linked: str
) -> None:
    """A link is never followed, though its target has a body: the half it
    stands for is missing, and the other half still loads."""
    target = tmp_path / "target.md"
    target.write_text("## Current task\n\nLINKED TARGET\n")
    texts = {"TASK.md": TASK, "TODO.md": TODO}
    for name, text in texts.items():
        if name == linked:
            (project / name).symlink_to(target)
        else:
            (project / name).write_text(text + "\n")
    rest = context(load_frame(plugin, project, tmp_path))
    assert "LINKED TARGET" not in rest
    if linked == "TASK.md":
        assert rest == f"\n{TODO}\n\nNo task frame.\n"
    else:
        assert rest == f"\n{TASK}\n\nNo todo.\n"


@pytest.mark.parametrize("linked", ["TASK.md", "TODO.md"])
def test_a_subdirectory_holding_only_a_link_is_not_the_root(
    plugin: Path, project: Path, tmp_path: Path, linked: str
) -> None:
    """A link does not make its directory the root, so the walk goes on to the
    git root's valid frame instead of stopping at a directory `_body`
    rejects."""
    (project / ".git").mkdir()
    (project / "TASK.md").write_text(TASK + "\n")
    (project / "TODO.md").write_text(TODO + "\n")
    target = tmp_path / "target.md"
    target.write_text("## Current task\n\nLINKED TARGET\n")
    below = project / "sub"
    below.mkdir()
    (below / linked).symlink_to(target)
    rest = context(load_frame(plugin, below, tmp_path))
    assert rest == f"\n{TASK}\n\n{TODO}\n"


def test_a_session_cwd_below_the_root_gets_the_frame(
    plugin: Path, project: Path, tmp_path: Path
) -> None:
    """The checkpoint writes at the project root; a session started in a
    subdirectory finds the files by walking up to it."""
    (project / ".git").mkdir()
    (project / "TASK.md").write_text(TASK + "\n")
    (project / "TODO.md").write_text(TODO + "\n")
    below = project / "sub" / "deeper"
    below.mkdir(parents=True)
    rest = context(load_frame(plugin, below, tmp_path))
    assert rest == f"\n{TASK}\n\n{TODO}\n"


def test_the_nearest_root_wins_over_the_git_root(
    plugin: Path, project: Path, tmp_path: Path
) -> None:
    """A directory holding TASK.md is a root, as the checkpoint judges one: the
    walk stops there, and the git root's files stay out."""
    (project / ".git").mkdir()
    (project / "TASK.md").write_text("## Current task\n\nOUTER TASK\n")
    (project / "TODO.md").write_text("## Remaining\n\n- OUTER TODO\n")
    nested = project / "sub"
    nested.mkdir()
    (nested / "TASK.md").write_text(TASK + "\n")
    below = nested / "deeper"
    below.mkdir()
    rest = context(load_frame(plugin, below, tmp_path))
    assert rest == f"\n{TASK}\n\nNo todo.\n"


def test_no_root_above_the_cwd_prints_nothing(
    plugin: Path, project: Path, tmp_path: Path
) -> None:
    """No ancestor holds `.git`, TASK.md or TODO.md: the hook prints nothing and
    exits 0, with no crash from the walk."""
    below = project / "sub"
    below.mkdir()
    for d in (below, *below.parents):
        assert not (d / ".git").exists(), d
        assert not (d / "TASK.md").is_file(), d
        assert not (d / "TODO.md").is_file(), d
    assert load_frame(plugin, below, tmp_path) == ""


def assert_no_markers_above(start: Path) -> None:
    """Nothing from `start` up holds `.git`, TASK.md or TODO.md."""
    for d in (start, *start.parents):
        assert not (d / ".git").exists(), d
        assert not (d / "TASK.md").is_file(), d
        assert not (d / "TODO.md").is_file(), d


def test_a_file_in_a_non_git_ancestor_is_not_read(
    plugin: Path, project: Path, tmp_path: Path
) -> None:
    """Outside a repository the walk does not climb: a TASK.md planted in a
    shared ancestor is never injected."""
    below = project / "sub"
    below.mkdir()
    assert_no_markers_above(below)
    (project / "TASK.md").write_text(TASK + "\n")
    assert load_frame(plugin, below, tmp_path) == ""


def test_a_non_git_cwd_holding_a_file_gets_its_frame(
    plugin: Path, project: Path, tmp_path: Path
) -> None:
    assert_no_markers_above(project)
    (project / "TASK.md").write_text(TASK + "\n")
    rest = context(load_frame(plugin, project, tmp_path))
    assert rest == f"\n{TASK}\n\nNo todo.\n"


def test_a_git_file_marks_the_root(plugin: Path, project: Path, tmp_path: Path) -> None:
    """`.git` as a file, the worktree and submodule form, is a git root."""
    (project / ".git").write_text("gitdir: x\n")
    (project / "TASK.md").write_text(TASK + "\n")
    (project / "TODO.md").write_text(TODO + "\n")
    below = project / "sub" / "deeper"
    below.mkdir(parents=True)
    rest = context(load_frame(plugin, below, tmp_path))
    assert rest == f"\n{TASK}\n\n{TODO}\n"


def test_a_file_above_the_git_root_is_not_read(
    plugin: Path, project: Path, tmp_path: Path
) -> None:
    """The walk ends at the git root: with no file there, a TASK.md above the
    repository is never read."""
    assert_no_markers_above(project)
    (project / "TASK.md").write_text(TASK + "\n")
    repo = project / "repo"
    (repo / ".git").mkdir(parents=True)
    below = repo / "sub"
    below.mkdir()
    assert load_frame(plugin, below, tmp_path) == ""


@pytest.fixture
def hook(plugin: Path, monkeypatch: pytest.MonkeyPatch) -> ModuleType:
    """The built hook module, imported with its generated library on
    sys.path."""
    monkeypatch.syspath_prepend(str(plugin / "hooks"))
    spec = importlib.util.spec_from_file_location(
        "load_frame_under_test", plugin / "hooks" / "load_frame.py"
    )
    assert spec is not None
    assert spec.loader is not None
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def test_an_owned_git_root_resolves(hook: ModuleType, project: Path) -> None:
    """The baseline of the foreign-owner rows: same files, owner is the user."""
    assert_no_markers_above(project)
    (project / ".git").mkdir()
    (project / "TASK.md").write_text(TASK + "\n")
    below = project / "sub"
    below.mkdir()
    assert hook._root(below) == project


def test_a_foreign_owned_git_root_is_no_root(
    hook: ModuleType, project: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    """A `.git` owned by another user is no repository, as for git's
    `safe.directory`: with no other `.git` above, there is no root."""
    assert_no_markers_above(project)
    (project / ".git").mkdir()
    (project / "TASK.md").write_text(TASK + "\n")
    below = project / "sub"
    below.mkdir()
    owner = os.getuid()
    monkeypatch.setattr(os, "getuid", lambda: owner + 1)
    assert hook._root(below) is None


def test_a_foreign_git_is_skipped_for_an_owned_one_above(
    hook: ModuleType, project: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    """The search continues upward past a foreign `.git`: only `inner/.git` is
    foreign here, so the search settles on the owned `project`."""
    assert_no_markers_above(project)
    (project / ".git").mkdir()
    inner = project / "inner"
    (inner / ".git").mkdir(parents=True)
    owner = os.getuid()
    real_lstat = os.lstat

    class Foreign:
        st_uid = owner + 1

    def lstat(path: str | Path) -> os.stat_result | Foreign:
        return Foreign() if Path(path) == inner / ".git" else real_lstat(path)

    monkeypatch.setattr(os, "lstat", lstat)
    assert hook._root(inner) == project


def test_a_foreign_owned_cwd_without_git_is_no_root(
    hook: ModuleType, project: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    assert_no_markers_above(project)
    (project / "TASK.md").write_text(TASK + "\n")
    assert hook._root(project) == project
    owner = os.getuid()
    monkeypatch.setattr(os, "getuid", lambda: owner + 1)
    assert hook._root(project) is None


ALLOW = ("-c", "protocol.file.allow=always")


def add_submodule(parent: Path, source: Path, name: str) -> Path:
    """Commit `source` and mount it in `parent`; return the submodule."""
    for repo in (source, parent):
        if not (repo / ".git").exists():
            conftest.run_git(repo, "init", "-q")
    ident = ("-c", "user.email=t@t", "-c", "user.name=t")
    conftest.run_git(source, *ident, "commit", "-qm", "seed", "--allow-empty")
    conftest.run_git(parent, *ALLOW, "submodule", "add", "-q", str(source), name)
    return parent / name


@pytest.mark.parametrize("depth", [1, 2])
def test_a_submodule_session_gets_the_superprojects_frame(
    plugin: Path, project: Path, tmp_path: Path, depth: int
) -> None:
    """The checkpoint never writes inside a submodule, so a submodule's own
    TODO.md, at any depth, does not shadow the top superproject's files."""
    leaf = tmp_path / "leaf"
    leaf.mkdir()
    if depth == 2:
        inner = tmp_path / "inner"
        inner.mkdir()
        add_submodule(leaf, inner, "inner mod")
    mounted = [add_submodule(project, leaf, "sub mod")]
    if depth == 2:
        conftest.run_git(mounted[0], *ALLOW, "submodule", "update", "-q", "--init")
        mounted.append(mounted[0] / "inner mod")
    for sub in mounted:
        (sub / "TODO.md").write_text("## Remaining\n\n- SUBMODULE TODO\n")
    (project / "TODO.md").write_text(TODO + "\n")
    below = mounted[-1] / "below"
    below.mkdir()
    found = conftest.run_git(
        below, "rev-parse", "--show-superproject-working-tree", capture_output=True
    )
    assert Path(found.stdout.strip()) == (project, *mounted)[depth - 1]
    rest = context(load_frame(plugin, below, tmp_path))
    assert rest == f"\n{TODO}\n\nNo task frame.\n"


def test_without_git_the_root_is_still_found(
    hook: ModuleType, project: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    (project / ".git").mkdir()
    (project / "TASK.md").write_text(TASK + "\n")
    monkeypatch.setenv("PATH", "")
    assert hook._root(project) == project
