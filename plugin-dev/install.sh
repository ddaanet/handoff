#!/usr/bin/env bash
# Install the claude-plugin-dev toolkit in the current Claude Code plugin
# repository.
#
# First-time install (toolkit not yet vendored). A dist- tag's root tree
# IS plugin-dev/, so the tag being vendored also serves this file:
#
#     repo=ddaanet/claude-plugin-dev
#     cd /path/to/plugin
#     tag=$(git ls-remote --tags --refs --sort=-v:refname \
#             "https://github.com/$repo.git" 'dist-v*' \
#             | head -1 | sed 's|.*/||')
#     curl -fsSL "https://raw.githubusercontent.com/$repo/$tag/install.sh" \
#         | bash -s -- "$tag"
#
# Passing the resolved tag pins fetched script and vendored tree to one
# release; with no ref, the newest dist- tag is resolved here instead.
# Only the DIST tag (dist-vX.Y.Z) is vendorable -- a subtree add of the
# SOURCE tag (vX.Y.Z) copies this repo's whole working environment into
# the plugin. See the toolkit repo's docs/references/distribution.md,
# "Consumers vendor a split dist ref".
#
# The script will:
#   1. git subtree add the toolkit at plugin-dev/ (skipped if present)
#   2. add 'import "plugin-dev/release.just"' to justfile
#
# It leaves .claude/settings.json alone: the hooks ship as the plugin-rig
# plugin, and the next steps it prints say how to enable it.
#
# Re-run (after the toolkit is already vendored):
#
#     bash plugin-dev/install.sh
#
# Idempotent: re-running with everything already in place is a no-op.
set -euo pipefail

# Env-overridable so tests can point it at a local fixture repo.
TOOLKIT_URL="${TOOLKIT_URL:-git@github.com:ddaanet/claude-plugin-dev.git}"
TOOLKIT_PREFIX="plugin-dev"

ref="${1:-}"

# Run-in-target safety guard.
if [ ! -f ".claude-plugin/plugin.json" ]; then
    echo "error: .claude-plugin/plugin.json not found in $PWD" >&2
    echo "hint: run this script from a Claude Code plugin's root directory." >&2
    exit 1
fi

changed=()
setup=

# 1. Vendor the toolkit if missing.
if [ ! -d "$TOOLKIT_PREFIX" ]; then
    # The state of this repository is a local fact, so it is checked before the
    # network read below that resolves a missing ref: an unreachable remote must
    # not hide a refusal that needs no remote. Each of the three has its own
    # message, because `git rev-parse HEAD` fails outside a repository as well
    # as in one with no commits, and `git diff HEAD` fails in the second.
    git rev-parse --git-dir >/dev/null 2>&1 || {
        echo "error: not a git repository — run this from the plugin's repository root" >&2
        exit 1
    }
    # `subtree add` needs a commit to attach to; with none there is no HEAD to
    # diff against either.
    git rev-parse -q --verify HEAD >/dev/null || {
        echo "error: no commits yet — commit the plugin before vendoring" >&2
        exit 1
    }
    # A moved gitlore memory gitlink is the one dirt let through, as in
    # update.sh's dirt check, which this copies so the bootstrap script stays
    # runnable on its own: the store's path is read from .gitmodules by its
    # submodule name and excluded literally. `--ignore-submodules=untracked`
    # overrides the consumer's ignore settings, so any other moved gitlink
    # refuses under any of them. The index is compared too: `subtree add`
    # commits it, and a path staged and then reverted would ride that commit.
    memory=""
    if [ -f .gitmodules ]; then
        memory="$(git config -f .gitmodules --get submodule.gitlore-memory.path)" || memory=""
    fi
    dirt_specs=(.)
    [ -z "$memory" ] || dirt_specs+=(":(exclude,literal)$memory")
    if ! git diff --quiet --ignore-submodules=untracked HEAD -- "${dirt_specs[@]}" \
        || ! git diff --quiet --ignore-submodules=untracked --cached HEAD -- "${dirt_specs[@]}"; then
        echo "error: uncommitted changes — commit or stash before vendoring" >&2
        exit 1
    fi
    if [ -z "$ref" ]; then
        # Same resolver as update.sh's no-ref default. Kept as a copy here:
        # the bootstrap script must stay runnable on its own, without
        # depending on a sibling file.
        ref="$(git ls-remote --tags --refs --sort=-v:refname "$TOOLKIT_URL" 'dist-v*' | sed -n '1s|.*/||p')"
        if [ -z "$ref" ]; then
            echo "error: could not resolve a dist tag from $TOOLKIT_URL" >&2
            echo "hint: pass one explicitly: bash install.sh dist-vX.Y.Z" >&2
            exit 1
        fi
        echo "install: resolved newest dist tag: $ref"
    fi
    # Only a dist tag is vendorable. Every other ref -- source tag, branch,
    # sha -- resolves to the toolkit's root tree, which is its own working
    # environment: a `memory` gitlink, .claude/, CLAUDE.md, its own justfile.
    # Vendoring one copies all of that into this plugin and is invisible until
    # someone runs `git submodule status`, so it is refused, not warned about.
    case "$ref" in
      dist-v*) ;;
      v*)
          echo "error: '$ref' is a source tag — vendor the dist tag instead: dist-$ref" >&2
          exit 1
          ;;
      *)
          echo "error: '$ref' is not a dist tag — vendor dist-vX.Y.Z" >&2
          echo "       only the dist lineage contains the consumer-facing files." >&2
          exit 1
          ;;
    esac
    # A staged pointer would land in the commit `subtree add` makes, which
    # commits the index, so it is unstaged for the add and restored at exit to
    # the sha that was staged. Unlike update.sh's pull, an add into a new
    # prefix cannot stop on a merge conflict, so the restore is unconditional.
    if [ -n "$memory" ] && ! git diff --quiet --ignore-submodules=none --cached HEAD -- ":(literal)$memory"; then
        staged="$(git rev-parse ":$memory")"
        restage_memory() {
            git update-index --add --cacheinfo 160000 "$staged" "$memory"
        }
        trap restage_memory EXIT
        git reset -q -- ":(literal)$memory"
    fi
    # The ignore key, for the submodule named gitlore-memory only, hides its
    # pointer from `git subtree`'s own clean check, which refuses any tracked
    # change.
    git -c submodule.gitlore-memory.ignore=all subtree add --prefix="$TOOLKIT_PREFIX" "$TOOLKIT_URL" "$ref" --squash
    changed+=("$TOOLKIT_PREFIX/ (vendored at $ref)")
    setup=1
elif [ -n "$ref" ]; then
    echo "warning: $TOOLKIT_PREFIX/ already vendored — ignoring ref '$ref'." >&2
    echo "         to update, run: just update-plugin-dev $ref" >&2
fi

# 2. Justfile import.
import_line="import 'plugin-dev/release.just'"
if [ -f justfile ]; then
    if ! grep -qxF "$import_line" justfile; then
        # Trailing '\n': $(cat justfile) strips every trailing newline, so
        # without one the consumer's justfile comes back with no final newline.
        printf '%s\n\n%s\n' "$import_line" "$(cat justfile)" > justfile.tmp
        mv justfile.tmp justfile
        changed+=("justfile (added import)")
    fi
else
    cat > justfile <<EOF
$import_line

# Checks that run before every commit.
precommit:
    jq . .claude-plugin/plugin.json > /dev/null

# Checks that run before a release. Add slow or paid checks here.
prerelease: precommit
EOF
    changed+=("justfile (created)")
fi

if [ "${#changed[@]}" -eq 0 ]; then
    echo "claude-plugin-dev: already installed, nothing to do."
else
    echo "claude-plugin-dev: installed."
    for c in "${changed[@]}"; do
        echo "  - $c"
    done
    echo
    # The setup steps print on the run that vendors the toolkit, the one run that
    # knows it is a first install. Any other run changed only the justfile: it
    # asks for a commit of it and points at the manual, which lists the setup
    # steps for a plugin that has not finished them.
    if [ -n "$setup" ]; then
        echo "Next steps:"
        echo "  1. Define your precommit and prerelease recipes in justfile."
        echo "  2. Enable the toolkit's hooks in this project. The marketplace"
        echo "     is registered once per machine:"
        echo "     claude plugin marketplace add ddaanet/plugins"
        echo "     claude plugin install plugin-rig@ddaanet --scope project"
        echo "  3. Commit the changes:"
        echo "     git add $TOOLKIT_PREFIX justfile .claude/settings.json"
        echo "     git commit -m 'add claude-plugin-dev toolkit'"
        echo "  4. Set up the dogfood launcher: $TOOLKIT_PREFIX/manual/dogfood.md,"
        echo "     section Setup. Until then the SessionStart check"
        echo "     warns on every session."
        echo "  5. Create the copy the session loads, then launch claude from the"
        echo "     repo root; without the copy the session starts without the plugin:"
        echo "     just dogfood"
    else
        echo "Next step: commit the changes:"
        echo "     git add justfile"
        echo "     git commit -m 'update claude-plugin-dev wiring'"
        echo "If this plugin's setup is not finished, $TOOLKIT_PREFIX/README.md lists the steps."
    fi
fi
