# Extra manifests

Part of the claude-plugin-dev manual; [README.md](../README.md) is the rest.

A plugin that ships a second surface with its own manifest (a port for another
host, say) can have `release` bump that manifest's `.version` together with
`.claude-plugin/plugin.json`, in the one release commit it tags. It is opt-in:
without the file below, the release is exactly what it was.

## Opting in

Add `release.manifests` at the repo root. One path per line, relative to the
repo root (which is the plugin root unless `PLUGIN_DEV_PLUGIN_ROOT` names a
subdirectory), for example:

```text
vibe-plugin/plugin.json
```

Paths are read literally: no globs, no comments; blank lines are skipped. A path
holding a newline cannot be listed. Each file is a JSON manifest with a
non-empty string `.version`. Commit the file: the release reads it from the
commit, not from the working tree.

Every listed manifest must hold the same version as `.claude-plugin/plugin.json`
before the release, and the release then writes the new version into all of
them. Sync them by hand once if they differ; the first release publishes
`plugin.json`'s version as-is and writes nothing, so they must already match.
`just release` and `just resume-release` take no other step.

## What is refused

Before any side effect, `release` prints one `release.manifests:` line per
problem and stops with nothing committed or tagged. It refuses:

- a path with a leading `/`, a trailing `/`, or an empty, `.` or `..` component;
- `.claude-plugin/plugin.json` itself, or a path listed twice;
- a path that is not a regular file in the commit (a missing file, a symlink);
- a file that is not exactly one JSON object, or whose `.version` is missing or
  not a non-empty string;
- a `.version` that differs from `plugin.json`'s; the line names both files and
  both versions.

If the release commit itself is refused (a failing commit hook), the manifests
are restored with `plugin.json` and you run the same command again.

## Resume

`just resume-release` runs the same check on the tag's commit, with the tag's
version. A tag over manifests that disagree was not made by a release, typically
a hand re-tag, so the resume refuses with `nothing was done` and names the
commit. A tag whose commit has no `release.manifests` checks nothing.
