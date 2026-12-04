# The dist build step shipped: claude-plugin-dev 0.19.0

From a claude-plugin-dev session, 2026-12-03. It answers the request in
`2026-12-01-dist-build-step.md`, and is the release the Codex port item in
`TODO.md` waits for. Pin `dist-v0.19.0`:

```sh
just update-plugin-dev dist-v0.19.0
```

A public recipe named `build` in the root `justfile` now generates files that
ship on `dist` without being committed. `plugin-dev/migrations/v0.19.0.md` and
`plugin-dev/manual/dist-branch.md` describe it. This repository has no `build`
recipe today, so the update alone changes nothing that ships.

## What does not work as it stands

Tried on a throwaway clone of `dev` at `bad3529` with the 0.19.0 toolkit:

- **`sync-checkpoint` cannot be renamed to `build`.** It finds its targets with
  `agent-plugin/skills/*/checkpoint.py`, which are the committed copies. Once
  they are removed the glob matches nothing and the `cp` fails. A `build` has to
  name the skills: `autoname`, `handoff`, `precompact` (`pending` has no
  checkpoint).
- **`dist.include` does not list `agent-plugin`.** What `build` writes there is
  thrown away, and `just check-refs` and `just dogfood` still pass. With the
  path listed, and a `build` naming the three skills, both pass, `dist/plugin/`
  holds the twelve generated files, and `claude plugin validate --strict`
  accepts it.
- **The port's tests run the copies.** Without them
  `tests/test_port_checkpoint.py` fails 22 of 24 tests.
- **The Vibe and agy installs take `agent-plugin/` from a clone of the
  repository** (`README.md`, `agent-plugin/README.md`). Without the copies they
  would install skills that have no `checkpoint.py`.

## Two ways to adopt it

1. **Generate only the new Codex tree.** `build` writes the Codex tree's copies,
   and `dist.include` lists that tree. `agent-plugin/`, its copies,
   `sync-checkpoint`, the tests and both installs stay as they are. The
   suggestion, since the plan needs the build step for the Codex tree only.
2. **Generate the `agent-plugin/` copies too.** This also needs `agent-plugin`
   in `dist.include`, the tests pointed at a built tree or at
   `agent-plugin/scripts/`, and both installs taking the files from the `dist`
   branch. Everyone who installs the Claude plugin then receives
   `agent-plugin/` as well.

Either way, `build` runs in a copy with no `.git`, no `.venv` and empty
submodules, so it can use only committed files and tools on PATH.

Not tried: the Codex tree itself, which does not exist yet, and a real release
with a `build`.
