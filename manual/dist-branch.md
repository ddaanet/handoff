# The dist branch

Part of the claude-plugin-dev manual; [README.md](../README.md) is the rest.

The Anthropic plugin directory refuses a plugin folder that holds a gitlink, and
a plugin shipped from its repo root cannot drop one it mounts there, a gitlore
`memory` mount for one. A plugin can instead publish a branch, `dist`, holding
only the paths it lists. Nothing changes for a plugin without a `dist.include`.

To opt in:

1. Create `dist.include` at the repo root, one path per line, relative to the
   plugin root (the repo root, or the directory `PLUGIN_DEV_PLUGIN_ROOT` names,
   whose contents then sit at the `dist` tree's root): the plugin's shipped
   paths, for example

   ```text
   .claude-plugin
   skills
   hooks
   scripts
   README.md
   LICENSE
   ```

   Blank lines and lines starting with `#` are skipped, and a trailing `/` is
   allowed. `dist.include` ships only if it lists itself. Keep user
   documentation and design material apart: put what a user reads in `manual/`
   and list `manual`; never list `docs`, where design records live, since
   listing it ships them. The README links into `manual/` relatively, and
   reaches design by at most one absolute URL, in a Development line. A relative
   link into an unlisted directory dangles in the `dist` tree. `just check-refs`
   finds such links at commit time; a link to a file not yet committed passes it
   and still refuses the release.

2. Commit it. A release reads the list from the release commit, not the
   worktree.
3. Run `just release`. The first release creates `dist` as a root commit; each
   later one adds a commit on top. Each also pushes a `dist-vX.Y.Z` tag at that
   commit, and the marketplace entry gets `ref: dist`.
4. Point the plugin directory submission at the `dist` branch.

Opting in needs `claude` on PATH, because the release validates with
`claude plugin validate --strict`, on the tree at `HEAD` before it commits or
tags anything, and again on the release commit's tree before it pushes anything.
A refusal at the second point undoes the release commit and tag, so the same
command runs again once the cause is fixed. `just dogfood` then copies only the
listed paths into `dist/plugin/`, so the session loads what the branch will
hold.

A plugin can accept warnings that `--strict` would fail on, such as
`claude.ai refuses a plugin with files in its bin/ folder`, which a plugin that
ships `bin/` and is not published on claude.ai has no reason to fix. List each
warning's path in a root file `dist.validate-allow`, one per line, beside
`dist.include` and not listed in it, so it does not ship:

```text
# claude.ai refuses bin/; this plugin is not published there
bin
```

Blank lines and lines starting with `#` are skipped, and a line with a blank at
either end or a CRLF file is refused. The path is the one before the colon in
the validator's warning line, matched exactly; the message is not read. Each
validation reads the file from the commit it validates, `HEAD` and then the
release commit, and needs `jq` on PATH. It runs
`claude plugin validate --strict --json` and passes when the report holds no
error and every warning's path is listed; each accepted warning is printed. On a
failure it prints the validator's own report and names each warning not listed.
An entry that matches no warning does not fail the release: it is printed as
stale, to be removed. An entry accepts every warning whose path equals it, from
whichever file the validator reports it in: a path names a field, such as
`description` or `frontmatter`, so listing it for one file accepts that path's
warnings from the manifest and every skill, agent, command and hook file too.

To generate files the plugin ships instead of committing them, give the root
`justfile` a recipe named `build`. A release then runs `just build`, with no
arguments, in a copy of the release commit's files:

- It can read every file of the commit, with attributes applied. It cannot read
  git history or anything git ignores, such as `.venv`, and a submodule is an
  empty directory. A git command in it finds no repository, and a top-level git
  backtick in the justfile fails.
- Only the paths `dist.include` lists ship, and the list is read before the
  build runs, so editing it there changes nothing. A file the build writes under
  a listed path ships, even one git ignores, with its execute bit; a file it
  deletes does not. Everything else it writes is thrown away, and your working
  tree is not touched.
- By-products under a listed path ship too, a `__pycache__` for one; remove them
  in the recipe. A symlink under a listed path is refused.
- The recipe must be public: `just --summary` does not list a `[private]` one,
  so it does not count. An alias named `build`, a name that only contains
  `build` (`build-docs`) or a module's `x::build` does not count either.
- Its output goes to stderr. A failing build refuses the release, as does a
  justfile `just` cannot parse, or `just` missing from PATH.

`just dogfood` runs the same recipe in a copy of your working tree instead; see
[Promoting changes](dogfood.md#promoting-changes).

What each check does:

- **Refuses the release** (no commit, no tag, nothing pushed): a listed path
  that matches nothing once the build has run; a symlink or gitlink inside a
  listed path; no `.claude-plugin/plugin.json`, or one that is not JSON;
  `claude` missing from PATH or a validation failure; a Markdown reference in
  the tree whose target the tree does not hold, one `dist:` line each, as
  [`check-refs`](check-refs.md) reports it; `dist.include` present with
  `dist.sh` not vendored beside `release.sh`, which `just update-plugin-dev`
  fixes.
- **Refuses a line** of `dist.include`, naming it: an absolute path; a `..`, `.`
  or `.git` component; an empty component; a leading or trailing blank; any of
  `*`, `?`, `[`, `]` or a backslash, since paths are literal; a CRLF file.
- **Refuses the dogfood sync**, leaving the previous copy: the same bad lines, a
  listed path missing from the working tree, or with a `build` from its copy
  once the build has run, a failing build, a justfile `just` cannot parse,
  `just` missing from PATH, or `dist.include` present with `dist.sh` missing.
- **Warns and goes on**, saying the plugin goes to directory review rather than
  that it is blocked: more than 512 files; a file over 256 KiB that is not an
  image or a font; a root `README.md` under 40 words; no `LICENSE` file and no
  `license` in `plugin.json`.

A release that stopped partway is finished with `just resume-release`, which
takes a `dist` already on origin as it stands, builds one that is missing and
pushes only what is missing; a resume that fails validation undoes nothing. A
`dist-vX.Y.Z` tag that already points elsewhere, locally or on origin, is
refused and never moved, and `dist` is not pushed; `main` and the `vX.Y.Z` tag
may already be on origin by then.
