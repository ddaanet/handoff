#!/usr/bin/env bash
# shellcheck shell=bash  # sourced, never run: dogfood.sh, dist.sh and check-refs.sh source it
# shellcheck disable=SC2154  # $work is set by the sourcing script
# Sourced, from this script's own directory and into the caller's shell, never
# run on its own. Holds list_ignored, which dogfood.sh calls on its sync path,
# dist_source_excludes, which writes the rsync excludes of a source tree,
# dist_copy_worktree, which makes the copy a build runs in from a working tree,
# and the build's two functions, dist_has_build and dist_run_build. The callers
# set $dist_prefix, the name their messages open with, and $work, the scratch
# directory every function that needs scratch space reads. Executable like
# every shipped file that starts with #!.

# list_ignored <dir> <prefix>: print, NUL-terminated, the untracked ignored
# entries of the repo at <dir>, then those of each initialised submodule in
# turn, recursively, each entry as /<prefix><entry>, where <prefix> is <dir>
# relative to the root with a trailing slash ("" for the root itself). The
# root's ls-files does not descend into a submodule, whose own ignores would
# otherwise be copied, and git submodule foreach runs its command under sh,
# which has no read -d ''. A submodule is a gitlink, mode 160000 in
# ls-files -s, and is initialised when it holds a .git, file or directory.
# Each git listing goes to its own scratch file under $work and is read from
# there, never through a pipe or a process substitution: as a simple command,
# a git failure ends the script under errexit, which also holds in the
# recursion, called as a plain statement and never as a condition. Reads use
# fd 3, since the recursion runs inside the caller's loop. An entry holding
# * ? [ ] or a backslash, prefix included, ends the script before rsync runs
# or dist/ is touched, naming $dist_prefix: rsync reads the first four as wildcards and a backslash
# as an escape only when a wildcard is present, so such names are refused
# rather than escaped.
list_ignored() {
    local dir="$1" prefix="$2" ignored staged entry
    ignored="$(mktemp "$work/ignored.XXXXXX")"
    staged="$(mktemp "$work/staged.XXXXXX")"
    git -C "$dir" ls-files -z -o -i --exclude-standard --directory >"$ignored"
    while IFS= read -r -d '' -u 3 entry; do
        entry="$prefix$entry"
        case "$entry" in
            *'*'* | *'?'* | *'['* | *']'* | *\\*)
                printf "%s: ignored entry '%s' holds a pattern character (* ? [ ] or \\\\); it cannot be excluded from the copy\n" "$dist_prefix" "$entry" >&2
                exit 1
                ;;
        esac
        printf '/%s\0' "$entry"
    done 3<"$ignored"
    git -C "$dir" ls-files -z -s >"$staged"
    while IFS= read -r -d '' -u 3 entry; do
        [[ "${entry%% *}" == 160000 ]] || continue
        entry="${entry#*$'\t'}"
        [[ -e "$dir/$entry/.git" ]] || continue
        list_ignored "$dir/$entry" "$prefix$entry/"
    done 3<"$staged"
}

# dist_source_excludes <root> <file>: write to <file> the NUL-terminated rsync
# excludes of the tree at <root>: list_ignored's entries, then .git and
# /dist/plugin/. Reads $work for list_ignored's scratch files. The variables git
# names as repository-local are unset for the listings only, in a subshell, so
# an inherited GIT_INDEX_FILE neither fails the listing of a submodule nor reads
# another repository's index, and the caller's shell keeps them. A refused or
# failed listing exits the calling shell. The caller runs with errexit and calls
# this as a plain statement, never in a `||` or an `if` or inside $( ), where
# errexit is off for the whole of list_ignored. The subshell's status is tested
# by hand: bash 3.2 does not apply errexit to a subshell.
dist_source_excludes() {
    local rc
    (
        # shellcheck disable=SC2046  # word-splitting is the point: a var-name list
        unset $(git rev-parse --local-env-vars)
        list_ignored "$1" ""
    ) >"$2"
    rc=$?
    [ "$rc" -eq 0 ] || exit "$rc"
    printf '%s\0' '.git' '/dist/plugin/' >>"$2"
}

# dist_copy_worktree <root> <dest>: copy the working tree at <root> to the new
# directory <dest>: tracked and untracked files with their uncommitted edits, a
# submodule's files included, minus the excludes of dist_source_excludes, which
# it calls as a plain statement. Reads $work for its scratch files.
dist_copy_worktree() {
    local excludes
    excludes="$(mktemp "$work/copy-excludes.XXXXXX")"
    dist_source_excludes "$1" "$excludes"
    rsync -a --from0 --exclude-from=- "$1/" "$2/" <"$excludes"
}

# dist_has_build <dir>: exit 0 when <dir>'s own justfile has a public recipe
# named build, 1 when it has not, so it reads as a condition. A refusal is not a
# third status: it prints a $dist_prefix: line on stderr and exits the calling
# shell with 1, an explicit exit that an `if` or `||` around the call cannot
# turn into "no". Call it in the calling shell, never inside $( ) or a pipe,
# where that exit would only end the subshell and read as "no". With no justfile
# in <dir> the answer is 1 and just is not needed. A justfile that just cannot
# read, two justfiles just would refuse, or no just on PATH is refused. The
# justfile is named to just, so a parent's is never found, and build is matched
# as a whole word of `just --summary`: not build-docs, not a module's x::build,
# not a [private] recipe, which the summary omits. Every step that can fail is
# tested by hand: under an `if` errexit is off for the whole body. It writes
# just's stderr to $work/just.err.
dist_has_build() {
    local dir="$1" summary line
    dist_justfile "$dir"
    [ -n "$dist_jf" ] || return 1
    command -v just >/dev/null 2>&1 \
        || { printf '%s: %s is a justfile but just is not on PATH; the build cannot be detected\n' "$dist_prefix" "${dist_jf##*/}" >&2; exit 1; }
    if ! summary="$(just --justfile "$dist_jf" --working-directory "$dir" --summary 2>"$work/just.err")"; then
        printf '%s: %s does not parse, so its build recipes are unknown\n' "$dist_prefix" "${dist_jf##*/}" >&2
        while IFS= read -r line || [ -n "$line" ]; do
            printf '%s: just: %s\n' "$dist_prefix" "$line" >&2
        done < "$work/just.err"
        exit 1
    fi
    summary=" ${summary//$'\n'/ } "
    [[ "$summary" == *' build '* ]]
}

# dist_run_build <dir>: run `just build`, no arguments, in <dir>, against <dir>'s
# own justfile. The build's stdout goes to stderr: the caller's stdout carries a
# sha. The variables git names as repository-local are unset for it, and
# GIT_LITERAL_PATHSPECS too, and GIT_CEILING_DIRECTORIES names the physical
# path of <dir>'s parent, so a git command in the build neither inherits the
# caller's repository nor walks up from <dir> into one holding it. A build that
# fails is refused: a $dist_prefix: line on stderr and an explicit exit 1 of the
# calling shell.
dist_run_build() {
    local dir="$1" rc=0
    dist_justfile "$dir"
    [ -n "$dist_jf" ] || { printf '%s: no justfile in the build directory\n' "$dist_prefix" >&2; exit 1; }
    (
        # shellcheck disable=SC2046  # word-splitting is the point: a var-name list
        unset $(git rev-parse --local-env-vars) GIT_QUARANTINE_PATH GIT_LITERAL_PATHSPECS
        cd "$dir" || exit 1
        GIT_CEILING_DIRECTORIES="$(cd .. && pwd -P)"
        export GIT_CEILING_DIRECTORIES
        exec just --justfile "$dist_jf" --working-directory "$dir" build
    ) 1>&2 || rc=$?
    if [ "$rc" -ne 0 ]; then
        printf '%s: the build (just build) failed with status %s; nothing was built\n' "$dist_prefix" "$rc" >&2
        exit 1
    fi
}

# dist_justfile <dir>: sets dist_jf to <dir>'s one justfile, "" when it has none.
# just takes justfile or .justfile in any letter case, and refuses a directory
# that holds two, so this does too. Names are read NUL-delimited from find.
dist_justfile() {
    local f
    dist_jf=""
    while IFS= read -r -d '' f; do
        [ -f "$f" ] || continue
        if [ -n "$dist_jf" ]; then
            printf '%s: the build directory holds two justfiles, %s and %s, and just refuses a directory like that\n' \
                "$dist_prefix" "${dist_jf##*/}" "${f##*/}" >&2
            exit 1
        fi
        dist_jf="$f"
    done < <(find "$1" -maxdepth 1 \( -iname justfile -o -iname .justfile \) -print0)
}
