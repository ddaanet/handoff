# shellcheck shell=bash
# shellcheck source-path=SCRIPTDIR  # follow the sourced sibling (needs -x)
# Sourced by dogfood.sh for its sync mode, from dogfood.sh's own directory,
# never run on its own. It runs in dogfood.sh's shell, so dogfood.sh's `set`
# line and its root_dir helper apply here.

# The copy is the source tree minus what git ignores, in the repo or in any
# initialised submodule, minus .git, minus the copy itself. rsync gets the
# ignored paths as an exclude list (see list_ignored), each anchored with a
# leading slash and NUL-separated, so a name holding a space or a newline
# survives. The list is written out in full before rsync starts: fed through a
# pipe, a git failure would leave rsync running on a partial list, copying .git
# and recursing into the copy. Deletions propagate: a path that stops being
# source leaves the copy. rsync's stderr is left alone, and its exit status is
# the script's. Before anything else touches the tree, sync refuses a root with
# no plugin manifest, a root where git does not ignore dist/plugin/, and a PATH
# with no rsync; each refusal is one dogfood: line naming the path or the
# command, exit 1, dist/ untouched. Without the rsync check, the mkdir would
# leave an empty copy that the shim launches as a promoted one.
#
# With a dist.include at the root, the copy holds only the paths dist.sh paths
# lists, still from the working tree and still minus ignored paths. dist.sh
# writes its list to a file, never a pipe, and its status decides: 0 takes the
# allowlist, 3 (no dist.include) syncs as above, 1 or any other status refuses
# before dist/ is touched. The allowlisted sync hands rsync one NUL-delimited
# filter file as a merge: the ignored-path excludes first, so an ignored file
# inside a listed directory stays out, then a rule for each parent directory of
# a listed path, then the path itself, or for a directory the directory and its
# contents, then `- *` for the rest. A dist.include with no dist.sh beside this
# script refuses the sync, since copying without the list would ship what the
# list leaves out.
#
# With a dist.include and a public recipe named build in the root's justfile
# (dist_has_build, asked before any copy is made), the build runs first: the
# working tree is copied to $work/copy (dist_copy_worktree, which leaves out
# the ignored paths), `just build` runs there (dist_run_build), and the sync
# reads that copy instead of the root. The ignored-path excludes belong to the
# first copy only, so a generated file git ignores is synced. The list is
# still read from the root, never from the copy, and dist.sh checks each
# listed path in the copy. That sync compares by content (--checksum), since a
# build can give new content the old size and mtime. Every refusal, a failed build included, comes before
# dist/plugin/ is made or touched, and the EXIT trap removes $work whatever the
# status. The root's justfile is read only with a dist.include, so a plugin
# without one syncs as before.
#
# PLUGIN_DEV_PLUGIN_ROOT, when set to other than `.`, names the plugin's
# directory relative to <root>, and the copy holds that directory's contents:
# the manifest, the ignored paths and dist.sh's listed paths are read there,
# while dist.include, the justfile and the build stay at <root>.
sync_copy() {
    local root plugin dist status=0 allowlisted=0 base src compare=()
    root="$(root_dir && printf x)"
    root="${root%x}"
    # Not local: require_manifest reads it. plugin_root_sub is in plugin-root.sh.
    plugin_root_sub
    plugin="$root${sub:+/$sub}"
    require_manifest "$plugin" "$root"
    require_ignored_copy "$root"
    require_rsync
    # Not local: the EXIT trap reads it after sync_copy has returned.
    work="$(mktemp -d "${TMPDIR:-/tmp}/dogfood.XXXXXX")"
    trap 'rm -rf "$work"' EXIT
    # dist-build.sh lives beside dist.sh; dist_path, x-shielded.
    dist="$(dist_path && printf x)"
    dist="${dist%x}"
    # shellcheck source=dist-build.sh
    source "${dist%/dist.sh}/dist-build.sh"
    # shellcheck disable=SC2034  # read by dist-build.sh's functions
    dist_prefix=dogfood
    base="$root"
    if [[ -f "$dist" && -f "$root/dist.include" ]] && dist_has_build "$root"; then
        base="$work/copy"
        compare=(--checksum)
        dist_copy_worktree "$root" "$base"
        dist_run_build "$base"
        printf '%s\0' '.git' '/dist/plugin/' >"$work/excludes"
    else
        dist_source_excludes "$plugin" "$work/excludes"
    fi
    src="$base${sub:+/$sub}"
    if [[ -f "$dist" ]]; then
        bash "$dist" paths "$root" "$base" >"$work/listed" || status=$?
        case "$status" in
            0) allowlisted=1 ;;
            3) ;;
            # dist.sh has printed its dist: line.
            1) exit 1 ;;
            *)
                printf 'dogfood: %s paths exited %s; sync refused\n' "$dist" "$status" >&2
                exit 1
                ;;
        esac
    elif [[ -e "$root/dist.include" || -L "$root/dist.include" ]]; then
        printf 'dogfood: %s is not found, but %s/dist.include is present; sync refused\n' "$dist" "$root" >&2
        exit 1
    fi
    if [[ "$allowlisted" == 1 ]]; then
        filter_rules "$src" >"$work/filters"
    fi
    mkdir -p "$root/dist/plugin"
    if [[ "$allowlisted" == 1 ]]; then
        rsync -a ${compare[@]+"${compare[@]}"} --delete --delete-excluded --from0 --filter=". $work/filters" \
            "$src/" "$root/dist/plugin/"
    else
        rsync -a --delete --delete-excluded --from0 --exclude-from=- \
            "$src/" "$root/dist/plugin/" <"$work/excludes"
    fi
}

# filter_rules <dir>: print the NUL-delimited filter rules of an allowlisted
# sync, from $work/excludes and $work/listed, telling file from directory in <dir>,
# the tree being synced: the root, or the build's copy. A listed path is literal: dist.sh
# refused glob and escape characters. A symlink is not a directory to rsync, so
# it takes a file rule even when it names one.
filter_rules() {
    local rule p parent
    while IFS= read -r -d '' rule; do
        printf -- '- %s\0' "$rule"
    done <"$work/excludes"
    while IFS= read -r -d '' p; do
        parent="$p"
        while [[ "$parent" == */* ]]; do
            parent="${parent%/*}"
            printf -- '+ /%s/\0' "$parent"
        done
        if [[ -d "$1/$p" && ! -L "$1/$p" ]]; then
            printf -- '+ /%s/\0+ /%s/***\0' "$p" "$p"
        else
            printf -- '+ /%s\0' "$p"
        fi
    done <"$work/listed"
    printf -- '- *\0'
}

# dist_path: the physical path of dist.sh beside this script, printed with no
# trailing newline. Found the way root_dir finds the root, with the same x
# shield; each step is chained, since errexit is off inside $(...).
dist_path() {
    local here
    here="$(dirname "${BASH_SOURCE[0]}" && printf x)" &&
        (cd -P -- "${here%?x}" && printf '%s/dist.sh' "$PWD")
}

# require_manifest <plugin-dir> <root>: refuse a plugin directory with no
# manifest, naming the setting when one names the directory.
require_manifest() {
    if [[ -f "$1/.claude-plugin/plugin.json" ]]; then
        return
    elif [[ -n "$sub" ]]; then
        printf 'dogfood: PLUGIN_DEV_PLUGIN_ROOT=%s names no directory with a .claude-plugin/plugin.json in %s; sync refused\n' \
            "$PLUGIN_DEV_PLUGIN_ROOT" "$2" >&2
    else
        printf 'dogfood: %s/.claude-plugin/plugin.json not found; sync refused\n' "$1" >&2
    fi
    exit 1
}

# The trailing slash matters: a first sync has no dist/plugin yet, and git
# check-ignore on the bare name misses a /dist/plugin/ pattern. check-ignore
# exits 1 for "not ignored" and 128 for a git error; only the 1 is a refusal,
# a git error stops the script with git's own stderr.
require_ignored_copy() {
    local status=0
    git -C "$1" check-ignore -q dist/plugin/ || status=$?
    case "$status" in
        0) ;;
        1)
            printf 'dogfood: %s/dist/plugin/ is not git-ignored; sync refused\n' "$1" >&2
            exit 1
            ;;
        *) exit "$status" ;;
    esac
}

require_rsync() {
    if ! command -v rsync >/dev/null; then
        echo 'dogfood: rsync is not on PATH; sync refused' >&2
        exit 1
    fi
}
