# shellcheck shell=bash
# shellcheck disable=SC2154  # $tmp and $problems are dist.sh's
# Sourced by dist.sh for its validate subcommand, from dist.sh's own directory,
# never run on its own. It runs in dist.sh's shell, so dist.sh's `set` line and
# its die, problem and make_tmp helpers apply here.

cmd_validate() {
    [ $# -eq 1 ] || [ $# -eq 2 ] || die "usage: dist.sh validate <tree> [<commit>]"
    command -v claude >/dev/null 2>&1 \
        || die "claude is not on PATH; validate runs claude plugin validate --strict"
    local tree commit="" rc=0
    tree="$(git rev-parse --verify --quiet "$1^{tree}")" || die "'$1' is not a tree"
    if [ $# -eq 2 ]; then
        commit="$(git rev-parse --verify --quiet "$2^{commit}")" || die "'$2' is not a commit"
    fi
    make_tmp
    mkdir "$tmp/plugin"
    git archive "$tree" | tar -x -C "$tmp/plugin" || die "could not extract $tree"
    if [ -n "$commit" ] && git cat-file -e "$commit:dist.validate-allow" 2>/dev/null; then
        validate_allowing "$commit"
    fi
    # claude's stdout goes to stderr: this script's stdout carries nothing here.
    run_validate 1>&2 || rc=$?
    exit "$rc"
}

# validate_allowing <commit>: validate $tmp/plugin from claude's JSON report,
# passing a strict failure whose report holds no error and at least one
# warning, each with a path <commit>'s dist.validate-allow lists. Matching is
# on the path alone, exact: the message wording drifts between Claude Code
# versions and the code is null. An entry matching no warning is named as
# stale, not refused: a later Claude Code may drop or rename the warning, and
# the leftover entry must not block a release. Exits.
validate_allowing() {
    local rc=0 i n errors p m listed
    local allowed=() matched=() accepted=() unlisted=()
    command -v jq >/dev/null 2>&1 \
        || die "jq is not on PATH; validate reads claude's JSON report to apply dist.validate-allow"
    git cat-file blob "$1:dist.validate-allow" > "$tmp/accept"
    # One warning path per line; blank lines and # comments skipped. A blank at
    # either end is refused: exact matching would never match the entry.
    if grep -q $'\r' "$tmp/accept"; then
        die "dist.validate-allow has CRLF line endings (a carriage return); save it with LF"
    fi
    i=0
    while IFS= read -r p || [ -n "$p" ]; do
        i=$((i + 1))
        case "$p" in
            ''|'#'*) ;;
            [[:blank:]]*|*[[:blank:]]) problem "dist.validate-allow line $i '$p' has a leading or trailing blank" ;;
            *) allowed+=("$p") ;;
        esac
    done < "$tmp/accept"
    [ "$problems" -eq 0 ] || exit 1
    n=${#allowed[@]}
    run_validate --json > "$tmp/report" || rc=$?
    : > "$tmp/warnings"
    # A clean report (exit 0 under --strict) holds no warning: nothing to read.
    if [ "$rc" -ne 0 ] && ! {
        errors="$(jq -e '[.. | objects | .errors? | arrays | .[]] | length' "$tmp/report")" \
        && jq -j '.. | objects | .warnings? | arrays | .[]
            | "\(.path // "")\u0000\(.message // "")\u0000"' \
            "$tmp/report" > "$tmp/warnings"; }; then
        run_validate 1>&2 || true
        problem "claude plugin validate --json gave no report jq could read"
        exit "$rc"
    fi
    while IFS= read -r -d '' p && IFS= read -r -d '' m; do
        listed=0
        for ((i = 0; i < n; i++)); do
            [ "$p" != "${allowed[$i]}" ] || { listed=1; matched[i]=1; }
        done
        if [ "$listed" -eq 1 ]; then accepted+=("$p: $m"); else unlisted+=("$p"); fi
    done < "$tmp/warnings"
    if [ "$rc" -eq 0 ] || { [ "$errors" -eq 0 ] && [ "${#accepted[@]}" -gt 0 ] \
        && [ "${#unlisted[@]}" -eq 0 ]; }; then
        for m in ${accepted[@]+"${accepted[@]}"}; do
            printf 'dist: validate accepts a warning dist.validate-allow lists: %s\n' "$m" >&2
        done
        for ((i = 0; i < n; i++)); do
            [ -n "${matched[$i]:-}" ] || printf "dist: dist.validate-allow lists '%s', which matches no warning; remove the stale entry\n" "${allowed[$i]}" >&2
        done
        exit 0
    fi
    run_validate 1>&2 || true
    if [ "$errors" -gt 0 ]; then
        problem "claude plugin validate reported $errors error(s); dist.validate-allow accepts warnings only"
    elif [ "${#accepted[@]}" -eq 0 ] && [ "${#unlisted[@]}" -eq 0 ]; then
        problem "claude plugin validate failed with no warning for dist.validate-allow to accept"
    fi
    for p in ${unlisted[@]+"${unlisted[@]}"}; do
        problem "dist.validate-allow does not list the warning on '$p'"
    done
    exit "$rc"
}

# run_validate [<flag>...]: claude plugin validate --strict over $tmp/plugin.
run_validate() {
    (cd "$tmp/plugin" && claude plugin validate --strict "$@" "$tmp/plugin")
}
