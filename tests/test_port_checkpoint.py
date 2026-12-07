"""The port checkpoint end to end, and the skill copies' identity.

Each behavioural test runs skills/<skill>/checkpoint.py through python3 as the
skill protocol does — payload on stdin, cwd at a throwaway project root — and
asserts the writes and the directive output. The copy-identity test is the sync
guard: an edit lands in agent-plugin/scripts/ and reaches the caller skills
through `just sync-checkpoint`; a drifted copy fails here.
"""

from __future__ import annotations

import json
import shutil
import subprocess
import sys
from pathlib import Path
from typing import Any

import conftest
import pytest
import yaml
from conftest import dirty_memory, make_gitlore_repo, make_repo, run_git

# The repo top level, as check-size reserves for the toolkit: the tests run
# from anywhere pytest plants them, so resolve against this file's location.
REPO = Path(__file__).resolve().parent.parent
VIBE = REPO / "agent-plugin"
# Derived from the tree, as the `sync-checkpoint` recipe derives its targets: the
# skills carrying a checkpoint.py, and the canonical modules they copy.
SKILL_DIRS = tuple(
    sorted(p.parent.name for p in (VIBE / "skills").glob("*/checkpoint.py"))
)
MODULES = tuple(sorted(p.name for p in (VIBE / "scripts").glob("*.py")))

TASK = "## Current task\n\nPort the handoff plugin to Vibe; the tree is written."
TODO = "## Open decisions\n\n- None left.\n\n## Remaining\n\n- Run the gates."


def run_checkpoint(
    repo: Path, payload: dict[str, Any], *, skill: str = "handoff"
) -> subprocess.CompletedProcess[str]:
    """Run the named skill's checkpoint with the payload on stdin."""
    return conftest.run_checkpoint(
        repo,
        payload,
        command=(sys.executable, str(VIBE / "skills" / skill / "checkpoint.py")),
        with_session_id=False,
    )


def handoff_payload(**overrides: object) -> dict[str, object]:
    """Return a valid Vibe handoff payload, with overrides applied."""
    return {
        "skill": "handoff",
        "commit": "with-commit",
        "rename": "Some Title",
        "task": TASK,
        "todo": TODO,
        **overrides,
    }


@pytest.fixture
def project(tmp_path: Path) -> Path:
    """A throwaway project root: git init marks it for the root check."""
    return make_repo(tmp_path)


def test_copies_are_identical_to_the_canonical_scripts() -> None:
    """The sync guard: every skill module copy matches agent-plugin/scripts."""
    assert SKILL_DIRS
    assert MODULES
    for skill_dir in SKILL_DIRS:
        for module in MODULES:
            copy = VIBE / "skills" / skill_dir / module
            assert copy.is_file(), f"missing copy: skills/{skill_dir}/{module}"
            assert copy.read_bytes() == (VIBE / "scripts" / module).read_bytes(), (
                f"skills/{skill_dir}/{module} drifted from scripts/{module};"
                " run `just sync-checkpoint`"
            )


def test_handoff_writes_the_frame_and_names_the_clear(
    project: Path,
) -> None:
    """A handoff writes both files and ends on the one /clear line."""
    result = run_checkpoint(
        project,
        handoff_payload(rename="Port The Handoff Plugin To Vibe"),
    )
    assert result.returncode == 0, result.stderr
    assert (project / "TASK.md").read_text() == TASK
    assert (project / "TODO.md").read_text() == TODO
    last = result.stdout.rstrip("\n").splitlines()[-1]
    assert last == (
        "Written — type `/clear`, then `/rename Port The Handoff Plugin To Vibe`,"
        " when you are ready; the fresh session reads TASK.md and TODO.md first."
    )
    # One closing line, /clear before /rename; no separate rename part.
    assert last.index("`/clear`") < last.index("`/rename ")
    assert result.stdout.count("/rename") == 1
    assert "make the commit the request called for" in result.stdout
    assert (
        "the release commit is that commit: run the release, and commit beforehand "
        "only those of these changes it would not take. If the release fails or "
        "never runs, and you are not "
        "retrying it now, run `checkpoint.py` again with "
        "`without-commit`, `task` for the state as it now is and the release as an "
        "item in `todo`. If that run asks for a memory commit that already failed "
        "or was declined, count it as done and do not attempt it again."
    ) in result.stdout


def test_undecodable_ledger_counts_as_absent(project: Path) -> None:
    """A non-UTF-8 progress.md is no live ledger, not a traceback."""
    conftest.add_sdd_ledger(project)
    (project / ".superpowers/sdd/feature-plan/progress.md").write_bytes(b"\xff\n")
    result = run_checkpoint(project, handoff_payload())
    assert result.returncode == 0, result.stderr
    assert "Traceback" not in result.stderr


def test_composing_failure_precedes_the_first_write(tmp_path: Path) -> None:
    """With git off PATH, composing fails and TASK.md/TODO.md stay unwritten."""
    repo = make_gitlore_repo(tmp_path)
    dirty_memory(repo)
    env = conftest.git_free_env()
    env["PATH"] = str(tmp_path / "nowhere")
    result = subprocess.run(
        [sys.executable, str(VIBE / "skills" / "handoff" / "checkpoint.py")],
        input=json.dumps(handoff_payload()),
        cwd=repo,
        env=env,
        capture_output=True,
        text=True,
        check=False,
    )
    assert result.returncode != 0
    assert not (repo / "TASK.md").exists()
    assert not (repo / "TODO.md").exists()


def test_every_skill_frontmatter_is_yaml_with_string_name_and_description() -> None:
    """No gate reads the port skills' frontmatter: parse each as YAML."""
    skills = sorted((VIBE / "skills").glob("*/SKILL.md"))
    assert skills
    for skill in skills:
        lines = skill.read_text().splitlines()
        assert lines[0] == "---", skill
        end = lines.index("---", 1)
        meta = yaml.safe_load("\n".join(lines[1:end]))
        assert isinstance(meta, dict), skill
        assert isinstance(meta.get("name"), str), skill
        assert isinstance(meta.get("description"), str), skill


def test_claude_continue_key_is_unknown(project: Path) -> None:
    """The Claude schema's `continue` is rejected before anything is written."""
    result = run_checkpoint(
        project,
        handoff_payload(**{"continue": True}),
    )
    assert result.returncode == 2
    assert 'unknown key "continue"' in result.stderr
    assert not (project / "TASK.md").exists()


def test_task_over_limit_rejected_and_nothing_written(project: Path) -> None:
    """A 1001-character prose body exits 2; the absent file proves the order."""
    result = run_checkpoint(
        project,
        handoff_payload(task="## Current task\n\n" + "word " * 300),
    )
    assert result.returncode == 2
    assert "the limit is 1000" in result.stderr
    assert not (project / "TASK.md").exists()
    assert not (project / "TODO.md").exists()


def test_precompact_writes_the_task_and_names_the_compact(
    project: Path,
) -> None:
    """Precompact writes TASK.md as handoff does, and the output is the
    closing line alone: the /compact line with its direction."""
    (project / "TASK.md").write_text("## Current task\n\nstale\n")
    result = run_checkpoint(
        project,
        {
            "skill": "precompact",
            "commit": "without-commit",
            "task": TASK,
            "todo": {"action": "keep"},
        },
        skill="precompact",
    )
    assert result.returncode == 0, result.stderr
    assert (project / "TASK.md").read_text() == TASK
    assert result.stdout == (
        "Once everything above is done, end on one line, the command the user"
        " pastes to compact:\n"
        "`/compact TASK.md and TODO.md survive this"
        " compaction on disk and are the task frame: do not reproduce them."
        " State the current task and its next action as the conversation now"
        " stands, and say the next turn first reads TASK.md and TODO.md from"
        " disk.`\n"
    )


def test_the_compact_line_is_a_module_swap(project: Path, tmp_path: Path) -> None:
    """A skill copy whose `_checkpoint_host.py` alone differs ends on the bare
    `/compact`, with a lead-in that fits a bare command: the host seam is the
    module, and nothing else in the closing line knows the direction."""
    skill = tmp_path / "precompact"
    shutil.copytree(
        VIBE / "skills" / "precompact",
        skill,
        ignore=shutil.ignore_patterns("__pycache__"),
    )
    (skill / "_checkpoint_host.py").write_text(
        'COMPACT_LEAD = "Once everything above is done, end on one line,'
        ' the command the user types to compact:"\n'
        'COMPACT_COMMAND = "`/compact`"\n'
        'COMMIT_ESCALATION = ""\n'
    )
    result = conftest.run_checkpoint(
        project,
        {
            "skill": "precompact",
            "commit": "without-commit",
            "task": TASK,
            "todo": {"action": "keep"},
        },
        command=(sys.executable, str(skill / "checkpoint.py")),
        with_session_id=False,
    )
    assert result.returncode == 0, result.stderr
    assert result.stdout == (
        "Once everything above is done, end on one line, the command the user"
        " types to compact:\n`/compact`\n"
    )


def test_precompact_without_task_errors_and_keeps_the_task_file(
    project: Path,
) -> None:
    """An absent `task` is a named error under precompact, not a removal."""
    (project / "TASK.md").write_text(TASK)
    result = run_checkpoint(
        project,
        {
            "skill": "precompact",
            "commit": "without-commit",
            "todo": {"action": "keep"},
        },
        skill="precompact",
    )
    assert result.returncode == 2
    assert "task: required" in result.stderr
    assert (project / "TASK.md").read_text() == TASK


@pytest.mark.parametrize(
    ("skill", "key", "value"),
    [
        ("precompact", "compact", True),
        ("precompact", "compact", "keep the parser work"),
        ("precompact", "clear", True),
        ("handoff", "clear", True),
        ("handoff", "compact", False),
    ],
)
def test_transition_keys_are_unknown(
    project: Path, skill: str, key: str, value: object
) -> None:
    """No transition flag exists: `clear` and `compact` are unknown keys."""
    payload: dict[str, Any] = {
        "skill": skill,
        "commit": "without-commit",
        "task": {"action": "clear"},
        "todo": {"action": "keep"},
        key: value,
    }
    if skill == "handoff":
        payload["rename"] = "Some Title"
    result = run_checkpoint(project, payload, skill=skill)
    assert result.returncode == 2
    assert f'unknown key "{key}"' in result.stderr
    assert not (project / "TASK.md").exists()


def test_todo_edit_replaces_one_occurrence(project: Path) -> None:
    """An edit drops one item without carrying the whole list."""
    existing = "## Remaining\n\n- Old item.\n- Second item.\n"
    (project / "TODO.md").write_text(existing)
    result = run_checkpoint(
        project,
        {
            "skill": "precompact",
            "commit": "with-commit",
            "task": {"action": "clear"},
            "todo": {"action": "edit", "old_string": "- Old item.", "new_string": ""},
        },
        skill="precompact",
    )
    assert result.returncode == 0, result.stderr
    assert (project / "TODO.md").read_text() == "## Remaining\n\n\n- Second item.\n"
    assert result.stdout.rstrip("\n").splitlines()[-1].startswith("`/compact ")


def test_autoname_prints_the_rename_line_and_writes_nothing(
    project: Path,
) -> None:
    """Autoname's only output is the title and the user-run /rename."""
    result = run_checkpoint(
        project, {"skill": "autoname", "rename": "Try Guard"}, skill="autoname"
    )
    assert result.returncode == 0, result.stderr
    assert "/rename Try Guard" in result.stdout
    assert not (project / "TASK.md").exists()


def test_autoname_succeeds_outside_a_project(tmp_path: Path) -> None:
    """Autoname writes nothing, so a cwd with no project marker is fine."""
    result = run_checkpoint(
        tmp_path, {"skill": "autoname", "rename": "Try Guard"}, skill="autoname"
    )
    assert result.returncode == 0, result.stderr
    assert "/rename Try Guard" in result.stdout


def test_autoname_refuses_boundary_fields(project: Path) -> None:
    """A boundary field under autoname names the field, exit 2."""
    result = run_checkpoint(
        project,
        {"skill": "autoname", "rename": "Try Guard", "commit": "with-commit"},
        skill="autoname",
    )
    assert result.returncode == 2
    assert 'commit: forbidden when skill is "autoname"' in result.stderr


def test_memory_directive_names_the_dirty_submodule(tmp_path: Path) -> None:
    """A dirty gitlore-memory submodule sends the agent to gitlore:commit.

    The order is the approval's guard: the memory directive comes first, the
    commit act (carrying the gitlink gitlore:commit staged) after it, and the
    closing line last, so the user is shown /clear only once the memory commit
    has been approved and made.
    """
    project = make_gitlore_repo(tmp_path)
    dirty_memory(project)
    result = run_checkpoint(
        project,
        handoff_payload(),
    )
    assert result.returncode == 0, result.stderr
    out = result.stdout
    assert "gitlore memory has uncommitted changes:" in out
    assert "Commit them through the gitlore:commit skill" in out
    assert "the memory gitlink `gitlore:commit` staged" in out
    assert "leave the memory pointer out" not in out
    memory = out.index("gitlore memory has uncommitted changes:")
    commit = out.index("make the commit the request called for")
    closing = out.index("type `/clear`")
    assert memory < commit < closing
    assert out.rstrip("\n").splitlines()[-1].startswith("Written — type `/clear`")
    # The shared host module's escalation sentence is empty: Vibe and agy get
    # neither directive extended.
    assert "escalated" not in out
    assert (
        "Commit them through the gitlore:commit skill: invoke it before "
        "drafting a summary, and follow it.\n" in out
    )


def test_root_check_refuses_a_non_project_cwd(tmp_path: Path) -> None:
    """A cwd with no project marker errors naming root, before any write."""
    result = run_checkpoint(
        tmp_path,
        handoff_payload(),
    )
    assert result.returncode == 2
    assert "root: the cwd is not a project root" in result.stderr
    assert not (tmp_path / "TASK.md").exists()


def registered_submodule_project(tmp_path: Path) -> tuple[Path, Path]:
    """A superproject with a real submodule: a gitlink plus `.gitmodules`."""
    sub = make_repo(tmp_path, "sub")
    (sub / "seed.md").write_text("seed\n")
    run_git(sub, "add", "-A")
    run_git(sub, "-c", "user.email=t@t", "-c", "user.name=t", "commit", "-qm", "seed")
    superproject = make_repo(tmp_path, "super")
    run_git(
        superproject,
        "-c",
        "protocol.file.allow=always",
        "submodule",
        "add",
        "-q",
        str(sub),
        "memory",
    )
    return superproject, superproject / "memory"


def test_root_check_refuses_a_cwd_inside_a_submodule(tmp_path: Path) -> None:
    """A registered submodule's cwd errors naming root and the superproject."""
    superproject, submodule = registered_submodule_project(tmp_path)
    result = run_checkpoint(submodule, handoff_payload())
    assert result.returncode == 2
    assert "root: the cwd is inside a submodule of" in result.stderr
    assert str(superproject.resolve()) in result.stderr
    assert not (submodule / "TASK.md").exists()
    assert not (submodule / "TODO.md").exists()
    assert not (superproject / "TASK.md").exists()
    assert not (superproject / "TODO.md").exists()


def test_root_check_accepts_a_non_git_cwd_holding_task_md(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    """Outside any repo, a TASK.md makes the cwd a root and the files are
    written."""
    monkeypatch.setenv("GIT_CEILING_DIRECTORIES", str(tmp_path))
    plain = tmp_path / "plain"
    plain.mkdir()
    (plain / "TASK.md").write_text("old\n")
    result = run_checkpoint(plain, handoff_payload(commit="without-commit"))
    assert result.returncode == 0, result.stderr
    assert (plain / "TASK.md").read_text() == TASK
    assert (plain / "TODO.md").is_file()


def test_root_check_accepts_the_superproject_of_a_submodule(tmp_path: Path) -> None:
    """The paired positive: the same fixture from its root writes there."""
    superproject, submodule = registered_submodule_project(tmp_path)
    result = run_checkpoint(superproject, handoff_payload())
    assert result.returncode == 0, result.stderr
    assert (superproject / "TASK.md").is_file()
    assert (superproject / "TODO.md").is_file()
    assert not (submodule / "TASK.md").exists()


@pytest.mark.parametrize(
    ("count", "accepted"),
    [(800, True), (801, False)],
    ids=["exactly_the_cap_accepted", "one_over_rejected"],
)
def test_todo_entry_cap_boundary(project: Path, count: int, *, accepted: bool) -> None:
    """A top-level TODO.md item is at most 800 characters (FR14)."""
    todo = "## Remaining\n\n- " + "a" * (count - 2) + "\n"
    result = run_checkpoint(project, handoff_payload(todo=todo))
    if accepted:
        assert result.returncode == 0, result.stderr
        assert (project / "TODO.md").read_text() == todo
    else:
        assert result.returncode == 2
        assert "line 3" in result.stderr
        assert f"is {count} characters, the limit is 800" in result.stderr
        assert "plans/" in result.stderr
        assert not (project / "TODO.md").exists()
        assert not (project / "TASK.md").exists()


def test_todo_keep_over_an_oversized_file_rejected(project: Path) -> None:
    """`keep` checks the file as it stands; `clear` over it passes."""
    existing = "## Remaining\n\n- " + "a" * 900 + "\n"
    (project / "TODO.md").write_text(existing)
    result = run_checkpoint(project, handoff_payload(todo={"action": "keep"}))
    assert result.returncode == 2
    assert "line 3" in result.stderr
    assert (project / "TODO.md").read_text() == existing
    result = run_checkpoint(project, handoff_payload(todo={"action": "clear"}))
    assert result.returncode == 0, result.stderr
    assert not (project / "TODO.md").exists()


def test_todo_keep_reads_a_stray_byte_leniently(project: Path) -> None:
    """A non-UTF-8 byte in a kept TODO.md does not refuse the call, as on the
    Claude side: the cap check reads it with the byte replaced."""
    (project / "TODO.md").write_bytes(b"## Remaining\n\n- short \xff item\n")
    result = run_checkpoint(project, handoff_payload(todo={"action": "keep"}))
    assert result.returncode == 0, result.stderr
