#!/usr/bin/env bash
# Uncached precommit check: the Vibe and Codex manifests' versions equal the
# Claude manifest's.
#
# The toolkit's `release` bumps all three manifests, the other two through the
# committed release.manifests, and itself refuses a mismatch, but only at
# release time. This gate catches a drift (a hand edit of one manifest) at the
# commit that makes it. See docs/design/release-infrastructure.md.
#
# All three manifests are required. The check is repo-local (unlike the toolkit's
# guards), so a missing file is an error, not a benign absence: this plugin
# ships all three surfaces.
set -euo pipefail

main() {
    local root="${1:-.}"
    local claude_manifest="$root/.claude-plugin/plugin.json"
    local vibe_manifest="$root/agent-plugin/plugin.json"
    local codex_manifest="$root/codex-plugin/.codex-plugin/plugin.json"
    local claude_version vibe_version codex_version

    # A failing read_version runs in the command substitution, where fail's
    # exit ends only the subshell; the failed assignment then aborts the
    # script under set -e, after fail has printed the refusal.
    claude_version="$(read_version "$claude_manifest")"
    vibe_version="$(read_version "$vibe_manifest")"
    codex_version="$(read_version "$codex_manifest")"

    if [[ "$claude_version" == "$vibe_version" && "$claude_version" == "$codex_version" ]]; then
        printf 'check-versions: equal (claude %s, vibe %s, codex %s)\n' \
            "$claude_version" "$vibe_version" "$codex_version"
        exit 0
    fi
    fail "vibe and codex must equal claude: $claude_manifest $claude_version, $vibe_manifest $vibe_version, $codex_manifest $codex_version"
}

# Prints the manifest's .version; fails on a missing file, a parse error or an
# empty .version. jq's stderr is dropped and its status routed through fail:
# otherwise its raw parse error (exit 5) would abort first and this script's
# own refusal message would never print.
read_version() {
    local manifest="$1" version status=0
    [[ -f "$manifest" ]] || fail "missing $manifest (run from the repo root)"
    version="$(jq -er '.version // empty' "$manifest" 2>/dev/null)" || status=$?
    if [[ "$status" -eq 5 ]]; then
        fail "unparseable .version in $manifest"
    elif [[ "$status" -ne 0 ]]; then
        fail "empty .version in $manifest"
    fi
    printf '%s\n' "$version"
}

fail() {
    printf 'check-versions: %s\n' "$1" >&2
    exit 1
}

main "$@"
