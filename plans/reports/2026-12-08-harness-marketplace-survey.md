# Report: how each agent harness discovers plugins from a catalog repository

2026-12-08. Evidence for the choice between one marketplace repository
(`ddaanet/plugins`, a catalog per harness) and one repository per harness.

## Method

- Source, shallow clones of the default branch on 2026-12-08: `openai/codex`
  at `0471024`, `badlogic/pi-mono` at `64dec65`, `sst/opencode` at `5b65d2f2`.
  Codex paths below are under `codex-rs/`.
- Installed: codex-cli 0.163.0, agy 1.5.22, vibe 3.0.1. Only `--help`, the
  installed Vibe Python source and agy's binary strings (its embedded
  changelog and remote-config defaults) were read; nothing was added,
  installed or configured.
- Docs: code.claude.com (Claude Code is closed source), antigravity.google
  (`/docs/marketplace.md`, `/docs/build-plugins.md`, `/docs/plugins.md`),
  docs.mistral.ai, docs.github.com (Copilot CLI).
- Prior reports read first: `2026-12-01-codex-platform-findings.md`,
  `2026-12-01-agy-platform-findings.md`, `2026-12-05-marketplace-naming.md`.

Tags: **[V]** read in source or docs; **[I]** inferred.

## Claude Code

- **Catalog**: yes. A marketplace is a directory or repo holding
  `.claude-plugin/marketplace.json`; that is the only path `claude plugin
  marketplace add` looks at. A file elsewhere in a repo is reachable only by
  declaring the marketplace in `extraKnownMarketplaces` with `path` on a
  `github`/`git` source ("`marketplace add` has no option for it"); the
  `path` default is `.claude-plugin/marketplace.json`. `add` also takes a
  path to a `.json` file (read in place, root = two levels up) or an https URL
  to a bare `marketplace.json` (then relative sources cannot resolve). [V
  https://code.claude.com/docs/en/plugins/marketplace-reference.md, "Marketplace
  file", "Marketplace sources", "Fields by type"]
- **Other harnesses' files**: the docs name no other path; nothing reads
  `.agents/plugins/` or `.codex-plugin/`. [V same page; closed source, so
  "reads nothing else" is docs-level only]
- **Entry sources**: relative `./path` (from the marketplace root, no `..`),
  `github` {repo, ref, sha}, `url` {url, ref, sha}, `git-subdir` {url,
  path, ref, sha}, `npm`, `archive`, `command`. So an entry can point at a
  subdirectory of the catalog repo, or a subdirectory of another repo at a ref
  or sha. [V same page, "Plugin sources"] The current `claude-plugins`
  catalog already uses `git-subdir` to other repos.
- **Naming**: install id is `<entry name>@<catalog "name">`; the repo name
  plays no part, except that a `github` marketplace's download folder
  `<owner>-<repo>` is reserved against a different marketplace. Name charset:
  letters, digits, `.`, `_`, `-`. Reserved list includes `agent-skills` and
  anything impersonating an official name. [V same page, "Reserved names",
  "Top-level fields"]

## OpenAI Codex CLI

- **Catalog**: yes. `codex plugin marketplace add <path | owner/repo[@ref] |
  git URL> [--ref] [--sparse PATH]`, then `codex plugin add P@M`. [V
  `cli/src/marketplace_cmd.rs:63-80`]
- **Paths and order**: first existing file of
  `.agents/plugins/marketplace.json`, `.agents/plugins/api_marketplace.json`,
  `.claude-plugin/marketplace.json`, `.cursor-plugin/marketplace.json`
  (`core-plugins/src/marketplace.rs:22-27`, `find_marketplace_manifest_path`
  `:321-331`, a `find_map` that stops at the first). Same list as 0.163.0
  (memory cites `:20-24` there). [V]
- **Other harnesses' files**: reads Claude's and Cursor's catalogs, but only as
  fallbacks: if `.agents/plugins/marketplace.json` exists, the
  `.claude-plugin/` file in the same repo is never read. [V `:321-331`] The
  catalog must sit at the clone's root: `add` validates the staged root
  (`core-plugins/src/marketplace_add.rs:169-172`), and `--sparse` narrows the
  checkout without moving the root. [V] An entry Codex cannot parse (e.g. a
  Claude-only `github`, `archive` or `command` source) is skipped with a
  warning, not fatal: the source enum is `#[serde(untagged)]` with an
  `Unsupported(JsonValue)` catch-all (`marketplace.rs:1080-1084`), dropped at
  `:1065`, and failed entries are skipped at `:1008-1021`. [V]
- **Entry sources**: `"./path"` or `{source: local}` (must start with `./`,
  must stay inside the marketplace root, resolved from the root, not from
  `.agents/plugins/`: `marketplace.rs:658-700`), `url` {url, path?, ref,
  sha}, `git-subdir` {url, path, ref, sha}, `npm` (`:1088-1112`). So a
  subdirectory of this repo or of another repo at a ref/sha. [V]
- **Naming**: marketplace id is the catalog's `name` field
  (`marketplace_add.rs:171`, `marketplace_add/source.rs:92-98`); charset ASCII
  letters, digits, `_`, `-`, **no dots**
  (`core-plugin-common/src/plugin_id.rs:51-75`); OpenAI's curated names are
  reserved (`marketplace_policy.rs:494-503`). [V]

## agy (Google Antigravity CLI)

- **Catalog**: only Google's. `plugin[@marketplace]` resolves against a
  remote-config list whose defaults are `antigravity-plugins-official` and
  `antigravity-plugins-partners`, each a `marketplace.json` on
  `www.gstatic.com` (binary strings, `"agy-plugin-marketplaces"`). No
  command or documented setting adds a third-party marketplace; publishing is
  through Google's partner intake form. `agy plugin link <mp> <target>`
  ("Generate link to a marketplace") is in the help; its usage text was not
  found in the strings and it was not run. [unexplored] [V `agy plugin --help`; docs
  `/docs/marketplace.md` "Install from your shell", `/docs/build-plugins.md`
  "Publish to the Antigravity Marketplace"] Whether a local settings override
  of that remote-config key is honoured: not checked. [unverified]
- **Install otherwise**: `agy plugin install <GitHub URL | local dir>`. The
  1.5.x changelog in the binary: "Added support for installing plugins
  directly from GitHub subpaths (with branch resolution)", and `validate`
  documents `https://github.com/<owner>/<repo>/tree/<branch>/<path>`. [V
  changelog in the binary strings; the `/tree/<branch>/<path>` form is
  documented for `validate` only, its use with `install` is inferred from that
  changelog line — I] A workspace's `.agents/plugins/<name>/` folder loads for
  that workspace only [V docs `/docs/build-plugins.md`]; so does an entry in
  `.agents/plugins.json` [V changelog string only; not in the docs].
- **Catalog paths in a repo**: none; agy never reads a `marketplace.json`
  from a third-party repo (`validate` accepts one as a target to check each
  listed plugin, not to install). [V help] Plugin manifest:
  `.antigravity-plugin/plugin.json` over root `plugin.json`, meant for
  multi-tool repos. [V `/docs/build-plugins.md` "Manifest location",
  "Warnings in multi-tool repositories"]
- **Other harnesses' files**: `agy plugin import claude` reads installed
  Claude plugins under `~/.claude/plugins/`, not catalogs; `install` converts a
  `.claude-plugin/plugin.json` tree. [V docs `/docs/plugins.md`,
  `/docs/migration/claude-code.md`; prior agy report]
- **Naming**: install by URL has no `@marketplace`; the plugin is known by its
  `plugin.json` `name` (kebab-case). [V `/docs/build-plugins.md`]

## Mistral Vibe

- **Catalog**: none. No install command (`vibe --help` lists only `mcp`); a
  plugin is a directory under `~/.vibe/plugins/<plugin>/` (user) or
  `./.vibe/plugins/<plugin>/` (project, trusted folders only), placed by hand.
  [V https://docs.mistral.ai/vibe/code/cli/plugins; no "marketplace" string
  in the installed `vibe/` or `mistralai_vibe_local_harness/` packages] Skills
  alone also come from an authenticated HTTP skills registry
  (`vibe/core/skills/registry/_client.py:44-89`, `{base_url}/skills/<id>`),
  a service API, not a catalog file in a repo. [V]
- **Other harnesses' files**: reads other harnesses' *plugin* manifests, not
  catalogs: root `plugin.json` with the Agent Plugins `$schema` wins, else
  `.codex-plugin/plugin.json`, `.claude-plugin/plugin.json`, Kimi and
  OpenCode markers (`vibe/core/plugins/_compatibility.py:140-162`); a
  directory matching more than one non-native format is not loaded. [V source,
  docs page]
- **Subdir / other repo**: no catalog entry exists to point anywhere; a user
  clones or copies the plugin directory. A clone of a repo whose root is the
  plugin installs as-is (`.git` is ignored in the digest, memory
  `vibe-plugin-bin-path.md`). [V memory; I that a catalog-repo subdirectory
  needs a manual copy or sparse clone]

## pi (pi-coding-agent)

- **Catalog**: none. `pi install npm:<pkg>[@v] | git:<host/owner/repo>[@ref] |
  <https URL> | <local path>`, written to `~/.pi/agent/settings.json` or
  `.pi/settings.json`. Discovery is the pi.dev package gallery, fed by the
  npm keyword `pi-package`. [V `packages/coding-agent/docs/packages.md:12-14,
  34-41, 78`]
- **Subdir / other repo**: a git source is a whole repository; the parser
  takes host, repo path and an `@ref`, with no subdirectory field
  (`packages/coding-agent/src/utils/git.ts:21-122`). A root `package.json`
  `pi` key can list resource paths anywhere in the repo, so one repo can expose
  one bundle. Git packages are identified by repository URL without the ref
  (`packages.md:151`), so a single repo yields **one** pi git package. [V]
- **Other harnesses' files**: no read of `.claude-plugin`, `.codex-plugin` or
  any `marketplace.json` in `src/` or `docs/` (grep). It reads Agent Skills
  `.agents/skills/`. [V `docs/skills.md:61`]

## opencode (sst/opencode)

- **Catalog**: none for plugins. Plugins are JS/TS: npm package names in
  `opencode.json` `plugin`, or files in `.opencode/plugins/` /
  `~/.config/opencode/plugins/`; `opencode plugin <module>` adds an npm module
  to the config. [V `services/site/src/docs/v1/content/plugins.mdx:18-61`,
  `cli.mdx:552-572`] The native `plugins` key takes the same thing, a string
  or `{package, options}` (`packages/schema/src/config/plugin.ts:6-11`); the
  `git` type in `config/plugin/reference.ts:41` is for doc references, not
  plugins. [V] Current source also
  takes absolute paths and `file://` URLs for a configured plugin
  (`packages/core/src/config/plugin/source.ts:143-170`). [V]
- **Skill index**: the config `skills.urls` takes base URLs; for each,
  opencode fetches `<url>/index.json` (`{skills: [{name, files}]}`) and
  downloads the listed files (`packages/core/src/config/normalize.ts:264-265`,
  `packages/core/src/skill/discovery.ts:51-55, 92-125`). Any URL path works, so
  a raw-file URL into a subdirectory of a catalog repo could serve it. [V source;
  not in the v1 docs, so possibly unreleased — I]
- **Other harnesses' files**: reads Claude's and Agent Skills' *skill* dirs,
  `.claude/skills/`, `~/.claude/skills/`, `.agents/skills/` [V
  `skills.mdx:18-30`]; no `marketplace.json` reader in `packages/` (grep). [V]

## Others met

- **GitHub Copilot CLI**: `copilot plugin marketplace add <owner/repo[#ref] |
  URL | path>`; catalog checked in order `marketplace.json`,
  `.plugin/marketplace.json`, `.github/plugin/marketplace.json`,
  `.claude-plugin/marketplace.json`. Entries: relative path, or `github`
  {repo, ref, path, sha}. Direct install also takes `OWNER/REPO:PATH`. [V
  https://docs.github.com/en/copilot/reference/copilot-cli-reference/cli-plugin-reference]
  So a root `marketplace.json` or `.plugin/marketplace.json` in a shared repo
  would be read by Copilot ahead of its own `.github/plugin/` file. [I]
- **Cursor**: `.cursor-plugin/marketplace.json`, known here only as Codex's
  last fallback (`marketplace.rs:26`). [V in Codex source; Cursor itself not
  surveyed]

## Summary

| harness | marketplace? | catalog paths & order | reads other harness's file? | entry → subdir / other repo? |
|---|---|---|---|---|
| Claude Code | yes, user-added | `.claude-plugin/marketplace.json` only (other path via settings `path`) | no [V docs] | yes: `./subdir`, `git-subdir`, `github`/`url` + ref/sha |
| Codex | yes, user-added | `.agents/plugins/marketplace.json` > `api_marketplace.json` > `.claude-plugin/` > `.cursor-plugin/`, first wins | Claude's and Cursor's, only as fallback | yes: `./subdir`, `git-subdir`, `url`+path, ref/sha, npm |
| agy | Google's two only | none from third-party repos | installs/converts a Claude plugin tree, not catalogs | n/a; install by GitHub subpath URL or local dir |
| Vibe | no | none | Claude/Codex/Kimi/OpenCode plugin manifests, not catalogs | n/a; manual copy into `~/.vibe/plugins/` |
| pi | no (npm gallery) | none | no | n/a; whole git repo or npm, one git package per repo URL |
| opencode | no for plugins; skill `index.json` by URL | none in repo; `<url>/index.json` | Claude skill dirs only | skill index at any URL path |
| Copilot CLI | yes | root `marketplace.json` > `.plugin/` > `.github/plugin/` > `.claude-plugin/` | Claude's, as last fallback | yes: `./subdir`, `github` + path/ref/sha |

## Conclusion

Only Claude Code and Codex (and, met in passing, Copilot CLI) read a catalog
from a user-supplied repository, and their paths do not collide: Claude reads
`.claude-plugin/marketplace.json`, Codex reads
`.agents/plugins/marketplace.json` first and so never sees the Claude file in
the same repo. Both catalogs must sit at the repository root, both can point
entries at subdirectories or other repos at a ref, and each takes the
marketplace id from its own file's `name` (Codex forbids dots). One repo can
therefore carry distinct Claude and Codex catalogs. Copilot's
`.github/plugin/marketplace.json` also fits, read ahead of the Claude file.
One overlap: `.agents/plugins/` is also agy's workspace-plugin folder, which
matters only to an agy session opened inside the catalog repo itself (a file
there is not a plugin folder; how agy treats it is not checked).

For agy, Vibe, pi and opencode there is no third-party catalog file to place,
so "a catalog per harness" does not exist for them in either layout; neither
option is forced by them. What they constrain is where plugin trees live:

- agy installs from a GitHub subpath URL, so a subdirectory of any repo works.
- Vibe has no installer; a clone of a repo whose root is the plugin installs
  as-is, a subdirectory needs a copy.
- pi identifies a git package by repository URL, so one repository is one pi
  git package; a root `package.json` can bundle resources from several
  subdirectories, and settings filters can narrow it, or npm can carry
  separate packages. [I, from `packages.md:151` and the filter section]

No harness forces one repository per harness for the catalogs. The nearest to
a forcing constraint is pi's one-git-package-per-repo identity, and it concerns
plugin trees, not catalogs, with npm and bundling as ways around it.
