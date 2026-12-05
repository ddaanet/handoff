#!/usr/bin/env python3
"""Generate the Codex tree's skills and hook library from committed files.

Usage: build_codex.py [OUTPUT_ROOT]  (default: the cwd)

Writes under OUTPUT_ROOT/codex-plugin/: `skills/<name>/` for each skill of
`agent-plugin/skills/`, its SKILL.md and, for a skill carrying a checkpoint, the
modules of `agent-plugin/scripts/` with `codex-plugin/_checkpoint_host.py` over
the shared host module; and `hooks/_checkpoint_lib.py`, the Claude loader's
library, which `hooks/load_frame.py` imports. The sources are read from the
repository this script sits in, with no git and no venv, as the dist build
allows. `skills/` is rewritten whole, so a skill or module dropped upstream does
not linger, and any `__pycache__` under the output tree is removed.
"""

from __future__ import annotations

import shutil
import sys
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
HOST = "_checkpoint_host.py"


def main(argv: list[str]) -> int:
    """Build into the output root named by argv, or the cwd."""
    if len(argv) > 2:
        print("usage: build_codex.py [OUTPUT_ROOT]", file=sys.stderr)
        return 2
    out = Path(argv[1] if len(argv) == 2 else ".") / "codex-plugin"
    port = REPO / "agent-plugin"
    modules = sorted((port / "scripts").glob("*.py"))

    skills = out / "skills"
    shutil.rmtree(skills, ignore_errors=True)
    for skill_md in sorted((port / "skills").glob("*/SKILL.md")):
        dest = skills / skill_md.parent.name
        dest.mkdir(parents=True)
        shutil.copyfile(skill_md, dest / "SKILL.md")
        if not (skill_md.parent / "checkpoint.py").is_file():
            continue
        for module in modules:
            source = REPO / "codex-plugin" / HOST if module.name == HOST else module
            shutil.copyfile(source, dest / module.name)
            shutil.copymode(module, dest / module.name)

    hooks = out / "hooks"
    hooks.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(
        REPO / "scripts" / "_checkpoint_lib.py", hooks / "_checkpoint_lib.py"
    )

    for cache in sorted(out.rglob("__pycache__"), reverse=True):
        shutil.rmtree(cache)
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
