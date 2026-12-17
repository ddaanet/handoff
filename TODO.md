## Remaining

- Release the port submodule fix (patch tier, 0.26.1): the released Codex hook cannot find the frame from inside a submodule; da87535e and 426d24cb fix it and are on `dev` past `v0.26.0`. Runs as `edify:release`, bumping `handoff` (tag + GH release) and `plugins` (marketplace entry). Trigger: my human partner asks for a release.
