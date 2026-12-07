#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR  # follow the sourced sibling (needs -x)
# The dist branch's one script. Run from a plugin repo's root, or given the
# root (paths), it reads the dist.include allowlist and does the jobs release.sh
# and dogfood.sh need:
#
#   enabled <commit>                     exit 0 when <commit> carries dist.include
#   tree <commit>                        print the sha of a tree holding exactly the listed paths,
#                                        refused when a Markdown reference in it leaves it
#   validate <tree> [<commit>]           claude plugin validate --strict on that tree, extracted;
#                                        it accepts the warnings <commit>'s dist.validate-allow lists
#   commit <src> <tree> <ver> [<parent>] print a commit of <tree>, author and committer copied from <src>
#   paths <root> [<dir>]                 print <root>/dist.include's paths, NUL-delimited; each must
#                                        exist in <dir>, which is <root> unless given
#
# The allowlist is one path per line, relative to the root. Blank lines and
# lines starting with # are skipped; a trailing / is stripped. Paths are
# literal: absolute paths, .. components, leading or trailing blanks, and the
# glob or escape characters * ? [ ] \ are refused.
#
# A refusal prints one dist: line per problem on stderr and exits 1; stdout
# carries only the result. `paths` exits 3, silently, when dist.include is
# absent: that is "not opted in", not a refusal. Warnings go to stderr,
# dist:-prefixed, and exit 0; they send the plugin to directory review, they do
# not block it. Warnings are computed on the result tree only.
set -euo pipefail
unset CDPATH   # else a `cd` may echo its target into a $(...) capture
export GIT_LITERAL_PATHSPECS=1

main() {
    local cmd="${1:-}"
    problems=0
    [ $# -eq 0 ] || shift
    case "$cmd" in
        enabled) cmd_enabled "$@" ;;
        tree) cmd_tree "$@" ;;
        validate) cmd_validate "$@" ;;
        commit) cmd_commit "$@" ;;
        paths) cmd_paths "$@" ;;
        *) die "unknown subcommand '$cmd': expected enabled, tree, validate, commit or paths" ;;
    esac
}

cmd_enabled() {
    [ $# -eq 1 ] || die "usage: dist.sh enabled <commit>"
    local commit
    commit="$(git rev-parse --verify --quiet "$1^{commit}")" || die "'$1' is not a commit"
    [ -n "$(git ls-tree --full-tree "$commit" -- dist.include)" ]
}

cmd_tree() {
    [ $# -eq 1 ] || die "usage: dist.sh tree <commit>"
    local commit manifest_sha i p path mode sha meta entry included
    local count tree
    commit="$(git rev-parse --verify --quiet "$1^{commit}")" || die "'$1' is not a commit"
    command -v jq >/dev/null 2>&1 || die "jq is not on PATH; tree reads the license from plugin.json"
    make_tmp
    [ -n "$(git ls-tree --full-tree "$commit" -- dist.include)" ] \
        || die "no dist.include in $commit: the plugin is not opted in"
    git cat-file blob "$commit:dist.include" > "$tmp/allow"
    read_allowlist "$tmp/allow" "$tmp/listed"

    listed=()
    while IFS= read -r -d '' p; do
        listed+=("$p")
    done < "$tmp/listed"
    count=${#listed[@]}
    matched=()
    i=0
    while [ "$i" -lt "$count" ]; do
        matched+=(0)
        i=$((i + 1))
    done

    # Every entry of the commit, recursive. An entry is in the result when it
    # equals a listed path or sits under one, and, after a build, when the build
    # left it a file (a gitlink: a directory) at that path.
    git ls-tree --full-tree -r -z "$commit" > "$tmp/ls"
    : > "$tmp/info"
    build_copy "$commit"
    while IFS= read -r -d '' entry; do
        meta="${entry%%$'\t'*}"
        path="${entry#*$'\t'}"
        read -r mode _ sha <<<"$meta"
        if [ "$built" -eq 1 ] && ! kept_by_build "$mode" "$path"; then
            continue
        fi
        mark_listed "$path"
        [ "$included" -eq 1 ] || continue
        case "$mode" in
            160000) problem "$path is a gitlink (submodule) in $commit; a gitlink cannot ship in the dist tree" ;;
            120000) problem "$path is a symlink in $commit; a symlink cannot ship in the dist tree" ;;
            *) printf '%s %s\t%s\0' "$mode" "$sha" "$path" >> "$tmp/info" ;;
        esac
    done < "$tmp/ls"
    if [ "$built" -eq 1 ]; then
        overlay_build "$commit"
    fi

    i=0
    while [ "$i" -lt "$count" ]; do
        if [ "${matched[$i]}" -eq 0 ]; then
            problem "dist.include lists '${listed[$i]}', which matches nothing in $commit"
        fi
        i=$((i + 1))
    done
    GIT_INDEX_FILE="$tmp/index" git update-index -z --index-info < "$tmp/info"
    tree="$(GIT_INDEX_FILE="$tmp/index" git write-tree)"
    git ls-tree --full-tree -r -l -z "$tree" > "$tmp/final"
    manifest_sha="$(git rev-parse --verify --quiet "$tree:.claude-plugin/plugin.json" || true)"
    if [ -z "$manifest_sha" ]; then
        problem "the dist tree has no .claude-plugin/plugin.json"
    elif ! git cat-file blob "$manifest_sha" | jq -e . >/dev/null 2>&1; then
        problem ".claude-plugin/plugin.json is not valid JSON"
    fi
    [ "$problems" -eq 0 ] || exit 1

    check_refs "$tree"
    warn_result "$tmp/final" "$manifest_sha"
    printf '%s\n' "$tree"
}

# mark_listed <path>: sets included to 1 when <path> equals a listed path or
# sits under one, and marks each such listed path as matching something.
mark_listed() {
    local i=0 p
    included=0
    while [ "$i" -lt "$count" ]; do
        p="${listed[$i]}"
        if [[ "$1" == "$p" || "$1" == "$p/"* ]]; then
            matched[i]=1
            included=1
        fi
        i=$((i + 1))
    done
}

# build_copy <commit>: check the commit's files out twice under $tmp, through a
# temporary index so neither the caller's index nor its worktree is read or
# written: $tmp/copy, which dist_has_build judges and where the build runs, and,
# only when the build exists, $tmp/orig, never touched. Sets built to 1 then,
# else 0. dist_has_build is the one judge of the justfile and answers 1, with no
# need of just, for a commit with none.
build_copy() {
    local here
    built=0
    copy="$tmp/copy"
    orig="$tmp/orig"
    here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
    # shellcheck source=dist-build.sh
    source "$here/dist-build.sh"
    # shellcheck disable=SC2034  # read by dist-build.sh's functions
    dist_prefix=dist
    work="$tmp"
    checkout_commit "$1" "$copy"
    if dist_has_build "$copy"; then
        checkout_commit "$1" "$orig"
        dist_run_build "$copy"
        built=1
    fi
}

# checkout_commit <commit> <dir>: <commit>'s files, its own attributes applied,
# in the new directory <dir>, a gitlink as an empty directory. <dir> is the work
# tree of the checkout: git reads .gitattributes from the work tree before the
# index, and checks out only what is under the current directory when that is
# inside the work tree, so the caller's would give its own attributes and, from
# a subdirectory, part of the commit.
checkout_commit() {
    mkdir "$2"
    GIT_INDEX_FILE="$tmp/copy.index" git read-tree "$1"
    GIT_INDEX_FILE="$tmp/copy.index" git --work-tree="$2" checkout-index -a
}

# kept_by_build <mode> <path>: exit 0 when the built copy still holds, at <path>,
# what a commit entry of <mode> there was: a regular file, or for a gitlink a
# directory. A symlink entry is never kept: the built copy's own symlinks are
# judged by overlay_build, so one the build replaced is not refused.
kept_by_build() {
    case "$1" in
        160000) [ -d "$copy/$2" ] && [ ! -L "$copy/$2" ] ;;
        120000) return 1 ;;
        *) [ -f "$copy/$2" ] && [ ! -L "$copy/$2" ] ;;
    esac
}

# overlay_build <commit>: after the build, every non-directory the copy holds
# under a listed path. A symlink or anything but a file is refused. A file whose
# bytes and execute bit equal its twin in $tmp/orig keeps the commit's entry,
# already in $tmp/info. Any other, whether the build added or changed it, is
# stored as the bytes it holds, no attribute applied, and its entry follows the
# commit's in $tmp/info, where the later record for a path wins.
overlay_build() {
    local f path sha x
    find "$copy" ! -type d -print0 | LC_ALL=C sort -z > "$tmp/after"
    while IFS= read -r -d '' f; do
        path="${f#"$copy"/}"
        mark_listed "$path"
        [ "$included" -eq 1 ] || continue
        if [ -L "$f" ]; then
            problem "$path is a symlink in the build of $1; a symlink cannot ship in the dist tree"
            continue
        elif [ ! -f "$f" ]; then
            problem "$path is neither a file nor a directory in the build of $1; it cannot ship in the dist tree"
            continue
        fi
        x="$(file_mode "$f")"
        if [ -f "$orig/$path" ] && [ ! -L "$orig/$path" ] && cmp -s "$orig/$path" "$f" \
            && [ "$(file_mode "$orig/$path")" = "$x" ]; then
            continue
        fi
        sha="$(git hash-object -w --no-filters -- "$f")"
        printf '%s %s\t%s\0' "$x" "$sha" "$path" >> "$tmp/info"
    done < "$tmp/after"
}

# file_mode <file>: 100755 when the owner's execute bit is set in <file>'s mode,
# else 100644. Read from the mode, never `[ -x ]`: that asks the kernel whether
# the file can run, which is false for every file on a noexec mount.
file_mode() {
    if [ -n "$(find "$1" -prune -perm -100)" ]; then
        printf '100755'
    else
        printf '100644'
    fi
}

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

cmd_commit() {
    [ $# -eq 3 ] || [ $# -eq 4 ] || die "usage: dist.sh commit <source-commit> <tree> <version> [<parent>]"
    local src tree version an ae ad cn ce cd msg parent=""
    src="$(git rev-parse --verify --quiet "$1^{commit}")" || die "'$1' is not a commit"
    tree="$(git rev-parse --verify --quiet "$2^{tree}")" || die "'$2' is not a tree"
    version="$3"
    an="$(git log -1 --format=%an "$src")"
    ae="$(git log -1 --format=%ae "$src")"
    ad="$(git log -1 --date=raw --format=%ad "$src")"
    cn="$(git log -1 --format=%cn "$src")"
    ce="$(git log -1 --format=%ce "$src")"
    cd="$(git log -1 --date=raw --format=%cd "$src")"
    msg="dist v$version from $src"
    if [ $# -eq 4 ]; then
        parent="$(git rev-parse --verify --quiet "$4^{commit}")" || die "'$4' is not a commit"
    fi
    # shellcheck disable=SC2086  # the -p flag and its parent are two words
    GIT_AUTHOR_NAME="$an" GIT_AUTHOR_EMAIL="$ae" GIT_AUTHOR_DATE="$ad" \
        GIT_COMMITTER_NAME="$cn" GIT_COMMITTER_EMAIL="$ce" GIT_COMMITTER_DATE="$cd" \
        git commit-tree "$tree" ${parent:+-p "$parent"} -m "$msg"
}

cmd_paths() {
    [ $# -eq 1 ] || [ $# -eq 2 ] || die "usage: dist.sh paths <root> [<dir>]"
    local root="$1" dir="${2:-$1}" p where
    where="$dir"
    [ "$dir" = "$root" ] || where="the build of $root"
    [ -f "$root/dist.include" ] || exit 3
    make_tmp
    read_allowlist "$root/dist.include" "$tmp/listed"
    while IFS= read -r -d '' p; do
        if [ ! -e "$dir/$p" ] && [ ! -L "$dir/$p" ]; then
            problem "dist.include lists '$p', which matches nothing in $where"
        fi
    done < "$tmp/listed"
    [ "$problems" -eq 0 ] || exit 1
    cat "$tmp/listed"
}

# check_refs <tree>: check-refs.sh's shipped check over the built tree, where
# every file is shipped, so a Markdown reference must resolve inside the tree.
# Each line it refuses with becomes one dist: line.
check_refs() {
    local refs_sh line
    refs_sh="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/check-refs.sh"
    [ -f "$refs_sh" ] || die "check-refs.sh is missing beside dist.sh; run just update-plugin-dev"
    if ! bash "$refs_sh" --tree "$1" >/dev/null 2>"$tmp/refs"; then
        while IFS= read -r line; do
            problem "$line"
        done < "$tmp/refs"
        [ "$problems" -gt 0 ] || problem "check-refs.sh failed on $1 and said nothing"
        exit 1
    fi
}

die() {
    printf 'dist: %s\n' "$1" >&2
    exit 1
}

problem() {
    printf 'dist: %s\n' "$1" >&2
    problems=$((problems + 1))
}

# make_tmp: sets tmp to a new scratch directory, as an absolute path: git is
# handed paths under it with --work-tree, which a relative TMPDIR would break.
make_tmp() {
    tmp="$(mktemp -d "${TMPDIR:-/tmp}/dist.XXXXXX")"
    tmp="$(cd "$tmp" && pwd -P)"
    trap 'rm -rf "$tmp"' EXIT
}

# read_allowlist <file> <out>: writes the normalised paths to <out>,
# NUL-delimited, and reports each refused line with problem(). A refused line
# is not matched against the tree, so it yields one refusal, not two.
read_allowlist() {
    local line n=0 p cr=$'\r'
    : > "$2"
    if grep -q "$cr" "$1"; then
        problem "dist.include has CRLF line endings (a carriage return); save it with LF"
        exit 1
    fi
    while IFS= read -r line || [ -n "$line" ]; do
        n=$((n + 1))
        case "$line" in
            ''|'#'*) continue ;;
            [[:blank:]]*|*[[:blank:]])
                problem "dist.include line $n '$line' has a leading or trailing blank"
                continue ;;
            /*)
                problem "dist.include line $n '$line' is absolute; listed paths are relative to the root"
                continue ;;
        esac
        case "/$line/" in
            */../*)
                problem "dist.include line $n '$line' has a .. component"
                continue ;;
        esac
        case "$line" in
            *'*'*|*'?'*|*'['*|*']'*|*\\*)
                problem "dist.include line $n '$line' has a glob or escape character (* ? [ ] or backslash); listed paths are literal"
                continue ;;
        esac
        p="${line%/}"
        case "/$p/" in
            */./*) problem "dist.include line $n '$line' has a . component"; continue ;;
            */.git/*) problem "dist.include line $n '$line' names .git"; continue ;;
        esac
        case "$p" in
            *//*|*/) problem "dist.include line $n '$line' has an empty component"; continue ;;
        esac
        printf '%s\0' "$p" >> "$2"
    done < "$1"
    [ "$problems" -eq 0 ] || exit 1
}

# warn <text>: one dist: warning on stderr. Every warning ends the same way.
warn() {
    printf 'dist: warning: %s; the plugin goes to directory review, it is not blocked\n' "$1" >&2
}

# warn_result <ls> <manifest-sha>: the result tree's warnings. <ls> holds the
# NUL-delimited records of git ls-tree --full-tree -r -l -z.
warn_result() {
    local rec meta sha size path n=0 readme_sha="" license_root=0 words
    while IFS= read -r -d '' rec; do
        n=$((n + 1))
        meta="${rec%%$'\t'*}"
        path="${rec#*$'\t'}"
        read -r _ _ sha size <<<"$meta"
        case "$path" in
            */*) ;;
            LICENSE*) license_root=1 ;;
        esac
        if [ "$path" = "README.md" ]; then
            readme_sha="$sha"
        fi
        if [ "$size" -gt 262144 ]; then
            case "$path" in
                *.png|*.jpg|*.jpeg|*.gif|*.webp|*.woff|*.woff2|*.ttf|*.otf) ;;
                *) warn "$path is $size bytes, over 256 KiB" ;;
            esac
        fi
    done < "$1"
    if [ "$n" -gt 512 ]; then
        warn "the tree has $n files, over 512"
    fi
    if [ -z "$readme_sha" ]; then
        warn "the tree has no root README.md"
    else
        words="$(git cat-file blob "$readme_sha" | wc -w | tr -d ' ')"
        if [ "$words" -lt 40 ]; then
            warn "README.md has $words words, under 40"
        fi
    fi
    if [ "$license_root" -eq 0 ] \
        && ! git cat-file blob "$2" | jq -e '(.license // "") != ""' >/dev/null 2>&1; then
        warn "no LICENSE file at the root and no license in plugin.json"
    fi
}

main "$@"
