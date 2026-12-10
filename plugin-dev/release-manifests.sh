# shellcheck shell=bash
# shellcheck disable=SC2034,SC2154  # globals shared with release.sh's shell
#
# Sourced by release.sh, never run on its own. The plugin's extra manifests:
# the files release.manifests lists, which the release commit bumps to the new
# version together with .claude-plugin/plugin.json. Absent release.manifests,
# every function here is a no-op.
#
# It runs in release.sh's shell, so release.sh's `set -euo pipefail` and its
# die/note helpers apply here. Both functions are called as the left side of an
# `||`, where bash suspends errexit, so each failing step is tested explicitly.

# The listed paths extra_manifests_check accepted, in list order. Read by
# extra_manifests_write and by rollback_bump (release-publish.sh).
extra_manifests=()
extra_problems=0

extra_manifests_check() {
    # $1 = a commit-ish, $2 = the version every listed manifest must hold there.
    # Reads release.manifests from that commit with git, never from disk: one
    # path per line, relative to the plugin root, literal (no globs, no
    # comments), blank lines skipped. Residual bound: a path holding a newline
    # cannot be listed. Prints one release.manifests: line per problem on stderr
    # and returns 1 when there is any; otherwise fills extra_manifests.
    local commit="$1" want="$2" list p seen=$'\n' entry mode got blob ver
    extra_manifests=()
    extra_problems=0
    list=$(git cat-file blob "$commit:release.manifests" 2>/dev/null) || return 0
    while IFS= read -r p; do
        [ -n "$p" ] || continue
        # A leading slash, an empty, . or .. component, or a trailing slash all
        # leave a "//", "/./" or "/../" in the padded path.
        case "/$p/" in
            *//* | */./* | */../*)
                extra_problem "'$p' is not in canonical form (relative, no empty, . or .. component)"
                continue ;;
        esac
        if [ "$p" = "$manifest" ]; then
            extra_problem "'$p' is the main manifest, which the release bumps itself; do not list it"
            continue
        fi
        case "$seen" in
            *$'\n'"$p"$'\n'*) extra_problem "'$p' is listed more than once"; continue ;;
        esac
        seen="$seen$p"$'\n'
        entry=""
        IFS= read -r -d '' entry < <(git ls-tree -z --full-tree "$commit" -- "$p") || true
        mode="${entry%% *}"
        got="${entry#*$'\t'}"
        if { [ "$mode" != 100644 ] && [ "$mode" != 100755 ]; } || [ "$got" != "$p" ]; then
            extra_problem "'$p' is not a regular file in $commit"
            continue
        fi
        blob=$(git cat-file blob "$commit:$p") || { extra_problem "could not read '$p' from $commit"; continue; }
        if ! jq empty <<<"$blob" 2>/dev/null; then
            extra_problem "'$p' is not valid JSON"
            continue
        fi
        if ! jq -es 'length == 1 and (.[0] | type == "object")' <<<"$blob" >/dev/null 2>&1; then
            extra_problem "'$p' is not exactly one JSON object"
            continue
        fi
        ver=$(jq -r '(.version? // empty) | select(type == "string" and length > 0)' <<<"$blob" 2>/dev/null) || ver=""
        if [ -z "$ver" ]; then
            extra_problem "'$p' has no .version that is a non-empty string"
            continue
        fi
        if [ "$ver" != "$want" ]; then
            extra_problem "$p is at $ver but $manifest is at $want; every listed manifest must hold the same version"
            continue
        fi
        extra_manifests+=("$p")
    done <<<"$list"
    [ "$extra_problems" -eq 0 ] && return 0
    extra_manifests=()
    return 1
}

extra_problem() {
    printf 'release.manifests: %s\n' "$1" >&2
    extra_problems=$((extra_problems + 1))
}

extra_manifests_write() {
    # Writes $V into each accepted manifest with write_version
    # (release-publish.sh), as bump_commit_tag writes the main one, and stages them for the one release commit.
    local p
    [ "${#extra_manifests[@]}" -gt 0 ] || return 0
    for p in "${extra_manifests[@]}"; do
        write_version "$p" || return 1
    done
    git --literal-pathspecs add -- "${extra_manifests[@]}"
}
