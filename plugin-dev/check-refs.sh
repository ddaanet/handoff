#!/usr/bin/env bash
# shellcheck source-path=SCRIPTDIR  # follow the sourced sibling (needs -x)
# Refuses broken Markdown references. Run from anywhere inside a plugin repo, as
# a dependency of its `precommit`; `dist.sh tree` runs it again, with --tree, on
# the tree it builds.
#
#   check-refs.sh                       both checks, the shipped set from dist.include
#   check-refs.sh --shipped <path>...   both checks, the shipped set given here
#   check-refs.sh --tree <tree>         every reference in <tree> resolves inside it
#
# A reference is an inline link or image, [text](target) or ![alt](target), or
# a reference definition, [label]: target, whose target is relative. A target
# with a scheme (https:, mailto:), a pure #anchor, an absolute /path, a
# footnote, an escaped \[bracket\], and anything inside a fenced code block, an
# inline code span or an HTML comment are not references; neither is a
# backticked path. The #fragment is dropped,
# <angle brackets> and a trailing "title" are read, and %XX escapes decoded. A
# target is resolved from the directory of the file that holds it.
#
# The files read are the Markdown files on disk that git does not ignore,
# tracked or not (`git ls-files -co --exclude-standard`), always from disk:
# never a file under plugin-dev/, the vendored toolkit (unless
# PLUGIN_DEV_SOURCE is non-empty, set by the repo that is its source), nor under
# plans/, nor one inside a submodule. Two checks:
#
#   resolves               the target exists: git lists it, tracked or
#                          untracked but not ignored, and it is on disk; or it
#                          is a directory holding such a file, or lies inside a
#                          submodule and is on disk. A target above the root
#                          leaves the repository. A file under an exempt path is
#                          skipped: the paths listed in refs.exempt at the root,
#                          one per line with # comments, or, with no such file,
#                          docs/changelog, whose dated records stay true about
#                          a file deleted later. plans/ is never read, like
#                          plugin-dev/ outside PLUGIN_DEV_SOURCE, whatever
#                          refs.exempt says.
#   shipped stays shipped  with a dist.include, or --shipped, a reference from
#                          a shipped file reaches a shipped file that exists.
#                          No exemption applies. The set is read by
#                          `dist.sh paths`; a path is shipped when it equals a
#                          listed path or lies under one, and the root is.
#                          An untracked target passes here; the dist build,
#                          reading the commit, refuses it until committed.
#
# With a dist.include, no --shipped and a public `build` recipe in the root
# justfile, the working tree is first copied to a scratch directory (what
# dogfood.sh copies) and built there. The listed paths are then taken from that
# copy, the Markdown read and the targets that exist alike, so a file the build
# generated, changed or deleted there is judged as the release ships it. The rest
# comes from the working tree, whatever the build did to it. The scratch
# directory goes on every exit.
#
# Every offending reference is one line on stderr, `docs/a.md:12: target —
# reason`, and the exit is 1. A pass prints one line naming the checks that ran
# and their counts.
#
# Bounds: an indented (four-space) code block is read as prose, since a list
# item's continuation looks the same; a backtick that never closes hides the
# rest of its paragraph, as an inline code span would.
set -euo pipefail
unset CDPATH   # else a `cd` may echo its target into a $(...) capture
export GIT_LITERAL_PATHSPECS=1

main() {
    local tree="" mode=disk
    have_shipped=0
    shipped=()
    while [ $# -gt 0 ]; do
        case "$1" in
            --tree)
                [ $# -eq 2 ] || die "usage: check-refs.sh --tree <tree>"
                mode=tree
                tree="$2"
                shift 2 ;;
            --shipped)
                shift
                [ $# -gt 0 ] || die "--shipped needs at least one path"
                have_shipped=1
                while [ $# -gt 0 ]; do
                    shipped+=("$(trim_slash "$1")")
                    shift
                done ;;
            *) die "unknown argument '$1': expected --shipped <path>... or --tree <tree>" ;;
        esac
    done
    here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
    bad=0
    tmp="$(mktemp -d "${TMPDIR:-/tmp}/check-refs.XXXXXX")"
    trap 'rm -rf "$tmp"' EXIT
    # shellcheck disable=SC2034  # read by dist-build.sh's functions
    dist_prefix=check-refs
    work="$tmp"
    if [ "$mode" = tree ]; then
        check_tree "$tree"
    else
        check_disk
    fi
}

check_disk() {
    local root f idx=0 rc=0 files=0 refs=0 skipped=0 sfiles=0 srefs=0
    local in_shipped is_exempt n raw res st copy=""
    root="$(git rev-parse --show-toplevel 2>/dev/null)" || die "not inside a git work tree"
    cd "$root"
    load_exempt
    if [ "$have_shipped" -eq 1 ]; then
        for f in "${shipped[@]}"; do
            [ -e "$f" ] || die "--shipped names '$f', which does not exist under $root"
        done
    elif [ -f dist.include ]; then
        # A build runs in a copy before the list is read: a listed path may be
        # one only the build creates. Asked in the root, before any copy.
        if dist_has_build "$root"; then
            copy="$tmp/copy"
            dist_copy_worktree "$root" "$copy"
            dist_run_build "$copy"
        fi
        bash "$here/dist.sh" paths "$root" ${copy:+"$copy"} > "$tmp/shipped" || rc=$?
        [ "$rc" -eq 0 ] || exit 1   # dist.sh has said why, on stderr
        while IFS= read -r -d '' f; do
            shipped+=("$f")
        done < "$tmp/shipped"
        have_shipped=1
    fi

    # One listing serves twice: the files to read, and the targets that
    # exist. A target exists when git lists it and it is on disk, or it is a
    # directory holding such a file, or it lies inside a listed directory (a
    # submodule, a nested repo), where the disk decides. So an ignored target
    # is refused, an untracked one the author is about to add is not, and the
    # match is exact-case on a case-folding filesystem too. After a build the
    # listing serves the unlisted paths only, and the copy the listed ones.
    git ls-files -z -co --exclude-standard > "$tmp/files"
    : > "$tmp/members"
    : > "$tmp/dirs"
    : > "$tmp/refs"
    names=()
    if [ -z "$copy" ]; then
        scan_listing "$tmp/files" ""
    else
        scan_listing "$tmp/files" "" 0
        find "$copy" ! -type d -print0 | LC_ALL=C sort -z > "$tmp/built"
        scan_listing "$tmp/built" "$copy/" 1
    fi

    classify "$tmp/members" "$tmp/dirs" "$tmp/refs" > "$tmp/classified"
    while IFS=$'\t' read -r idx in_shipped is_exempt n raw res st; do
        f="${names[$idx]}"
        [ "$is_exempt" -eq 1 ] || refs=$((refs + 1))
        [ "$in_shipped" -eq 0 ] || srefs=$((srefs + 1))
        if [ "$st" = disk ] && { [ -e "$res" ] || [ -L "$res" ]; }; then
            st=ok
        fi
        case "$st" in
            up) report "$f" "$n" "$raw" "leaves the repository" ;;
            ok)
                if [ "$in_shipped" -eq 1 ] && ! is_shipped "$res"; then
                    report "$f" "$n" "$raw" "is not shipped"
                fi ;;
            *)
                # check-ignore refuses the literal-pathspec magic exported above.
                if GIT_LITERAL_PATHSPECS=0 git check-ignore -q -- "$res" 2>/dev/null; then
                    report "$f" "$n" "$raw" "is ignored by git"
                else
                    report "$f" "$n" "$raw" "does not exist"
                fi ;;
        esac
    done < "$tmp/classified"

    [ "$bad" -eq 0 ] || exit 1
    local shipped_line="skipped (no dist.include)"
    if [ "$have_shipped" -eq 1 ]; then
        shipped_line="$srefs references from $sfiles shipped files"
    fi
    printf 'check-refs: resolves: %s references in %s files, %s exempt files skipped; shipped stays shipped: %s\n' \
        "$refs" "$files" "$skipped" "$shipped_line"
}

# scan_listing <list> <base> [<side>]: reads the NUL-delimited paths of <list>,
# each found at <base><path> on disk and named by <path> alone, with or without
# <base> in the list, so a built file is reported by its path in the plugin,
# never in the scratch copy. <side> keeps the shipped paths only (1) or the
# others only (0). Appends to the files check_disk classifies from and counts,
# which it shares with it.
scan_listing() {
    local list="$1" base="$2" side="${3:-}" f
    while IFS= read -r -d '' f; do
        f="${f#"$base"}"
        in_shipped=0
        if [ "$have_shipped" -eq 1 ] && is_shipped "$f"; then in_shipped=1; fi
        [ -z "$side" ] || [ "$in_shipped" -eq "$side" ] || continue
        if [ -d "$base$f" ] && [ ! -L "$base$f" ]; then
            printf '%s\n' "${f%/}" >> "$tmp/dirs"
            continue
        elif [ -e "$base$f" ] || [ -L "$base$f" ]; then
            printf '%s\n' "$f" >> "$tmp/members"
        fi
        in_scope_skip "$f" && continue
        case "$f" in
            *.md|*.markdown) ;;
            *) continue ;;
        esac
        # Not a regular file: a tracked file deleted from disk.
        [ -f "$base$f" ] || continue
        is_exempt=0
        if under_any "$f" ${exempt[@]+"${exempt[@]}"}; then is_exempt=1; fi
        if [ "$is_exempt" -eq 1 ]; then
            skipped=$((skipped + 1))
        else
            files=$((files + 1))
        fi
        [ "$in_shipped" -eq 0 ] || sfiles=$((sfiles + 1))
        [ "$is_exempt" -eq 0 ] || [ "$in_shipped" -eq 1 ] || continue
        names+=("$f")
        # shellcheck disable=SC2094  # reads $f, appends to $tmp/refs
        extract "$(dir_of "$f")" < "$base$f" \
            | sed "s/^/$idx	$in_shipped	$is_exempt	/" >> "$tmp/refs"
        idx=$((idx + 1))
    done < "$list"
}

# check_tree <tree>: the shipped check over a built tree, where every file is
# shipped. Reads blobs and paths from the object store, never from disk.
check_tree() {
    local tree entry meta path type sha files=0 refs=0 n raw res
    tree="$(git rev-parse --verify --quiet "$1^{tree}")" || die "'$1' is not a tree"
    git ls-tree -r -z --full-tree "$tree" > "$tmp/files"
    while IFS= read -r -d '' entry; do
        meta="${entry%%$'\t'*}"
        path="${entry#*$'\t'}"
        read -r _ type sha <<<"$meta"
        [ "$type" = blob ] || continue
        case "$path" in
            *.md|*.markdown) ;;
            *) continue ;;
        esac
        files=$((files + 1))
        git cat-file blob "$sha" | extract "$(dir_of "$path")" > "$tmp/refs"
        while IFS=$'\t' read -r n raw res; do
            refs=$((refs + 1))
            case "$res" in
                ..|../*) report "$path" "$n" "$raw" "leaves the repository" ;;
                *)
                    if ! in_tree "$tree" "$res"; then
                        report "$path" "$n" "$raw" "is not in the tree"
                    fi ;;
            esac
        done < "$tmp/refs"
    done < "$tmp/files"
    [ "$bad" -eq 0 ] || exit 1
    printf 'check-refs: in the tree: %s references in %s files\n' "$refs" "$files"
}

# in_tree <tree> <path>: the normalised path names an entry of the tree.
in_tree() {
    case "$2" in
        .) return 0 ;;
        ..|../*) return 1 ;;
    esac
    git rev-parse --verify --quiet "$1:$2" >/dev/null
}

# load_exempt: sets exempt=() from refs.exempt, or to the default. plans/ and
# plugin-dev/ are never listed here: the read loop drops them whatever the list
# says (plugin-dev/ unless PLUGIN_DEV_SOURCE is set).
load_exempt() {
    exempt=()
    if [ ! -f refs.exempt ]; then
        exempt=(docs/changelog)
        return
    fi
    read_path_list refs.exempt || die "cannot read refs.exempt"
    exempt=(${list_paths[@]+"${list_paths[@]}"})
}

# is_shipped <path>: the root holds every shipped path, so it counts as one.
is_shipped() {
    [ "$1" != . ] || return 0
    under_any "$1" ${shipped[@]+"${shipped[@]}"}
}

# under_any <path> <prefix>...: the path equals a prefix or lies under one.
under_any() {
    local p="$1" s
    shift
    for s in "$@"; do
        if [ "$s" = . ] || [ "$p" = "$s" ] || [[ "$p" == "$s/"* ]]; then
            return 0
        fi
    done
    return 1
}

trim_slash() {
    local p="$1"
    while [ "$p" != / ] && [[ "$p" == */ ]]; do p="${p%/}"; done
    printf '%s' "$p"
}

dir_of() {
    case "$1" in
        */*) printf '%s' "${1%/*}" ;;
    esac
}

report() {
    printf '%s:%s: %s — %s\n' "$1" "$2" "$3" "$4" >&2
    bad=$((bad + 1))
}

die() {
    printf 'check-refs: %s\n' "$1" >&2
    exit 1
}

# shellcheck source=check-refs-parse.sh
source "$(dirname "${BASH_SOURCE[0]}")/check-refs-parse.sh"
# shellcheck source=dist-build.sh
source "$(dirname "${BASH_SOURCE[0]}")/dist-build.sh"
# shellcheck source=exempt-list.sh
source "$(dirname "${BASH_SOURCE[0]}")/exempt-list.sh"

main "$@"
