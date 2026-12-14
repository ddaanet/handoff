# Release infrastructure delegated to claude-plugin-dev

Part of [handoff — Design](../design.md).

The `release` recipe and the `version-guard.sh` PreToolUse hook live
in the [claude-plugin-dev](https://github.com/ddaanet/claude-plugin-dev)
toolkit, vendored at `plugin-dev/` via `git subtree`. Rationale:

- The release dance — clean-tree check, version bump, tag, push, GH
  release, marketplace bump, plus a guard that refuses agent-driven
  version edits — is identical across every plugin we ship. Inlining
  it in each consumer's justfile produces drift; vendoring the source
  of truth keeps the contract one file.
- `git subtree --squash` rather than a submodule keeps the toolkit
  files visible in this repo's tree (no extra clone, no fragile
  pointer), and pinning to a tag makes upgrades explicit — the pinned
  version is `plugin-dev/VERSION`, which is the vendored tree's own record
  of it rather than a copy here that would rot at the next update.
- The toolkit's `release.just` requires consumers to define two
  recipes: `precommit`, the per-plugin checks that must pass before
  every commit, and `prerelease`, the gate `release` actually depends
  on. handoff's `precommit` lints its own manifests, syntax-checks
  scripts, and runs the handoff-specific hook + pytest suites, then the
  toolkit's `check-refs`, `check-size` and `check-frontmatter`, the second
  reading the root `size.exempt` for the files kept over its byte caps and the
  third refusing a skill whose frontmatter is not YAML (a cached
  `check-frontmatter-port` runs the same script over `agent-plugin/`, which
  the root check does not read); its
  `prerelease` is exactly `precommit`. The indirection exists so a
  plugin whose release gate is wider than its commit gate — slow or
  paid checks — can widen `prerelease` without slowing every commit.
- The release recipe also bumps the plugin's entry in the sibling
  `ddaanet/plugins` marketplace repo (path from `$MARKETPLACE_DIR`,
  set in `~/code/.envrc`, which this repo's `.envrc` pulls in with
  `source_up_if_exists`) and pushes that repo. A tag without a marketplace
  bump is invisible to end-users, so the recipe treats both pushes as
  one atomic release.

## The port surfaces and the coupled version

The port trees (`agent-plugin/`, for Vibe and agy, and `codex-plugin/`, for
Codex) are part of the same plugin, but the surfaces are interdependent and
separate: each has its own manifest, and the tag must carry all three at one
version. The committed `release.manifests` at the repo root lists
`agent-plugin/plugin.json` and `codex-plugin/.codex-plugin/plugin.json`, so
`just release <tier>` writes the new version into both and
`.claude-plugin/plugin.json` in the one commit it tags, and
`just resume-release` re-checks them; the release refuses beforehand a listed
manifest whose `.version` differs from the Claude one
(`plugin-dev/manual/release-manifests.md`).

`check-versions` (uncached, in `precommit`) requires the Vibe and Codex
versions to equal the Claude one and prints all three. It refuses everything
else, naming all three files and versions, as it does a missing, unparseable
or empty-version manifest. The release enforces the same equality, but only
when it runs; the gate catches a drift, a hand edit of one manifest, at the
commit that makes it. The release acts stay decoupled: the tag + GH release +
marketplace bump run for the Claude surface only. The Codex entry in
`ddaanet/plugins` tracks `ref: dist` and carries no version to bump; the Vibe
and agy installs are the documented per-consumer ones.

There is no port-side version guard hook: the toolkit's
`version-guard.sh` is a Claude `PreToolUse` hook the toolkit ships and
guards the Claude manifest; Vibe exposes `pre_tool`/`post_tool`, a real
surface the port leaves unused until something needs it. The release writes
the port versions, so no agent edit of them is needed to guard against, and
the gate covers a hand edit.

Updates: `just update-plugin-dev dist-vX.Y.Z` (recipe imported from
`release.just`; it refuses the bare `vX.Y.Z` source tag).
