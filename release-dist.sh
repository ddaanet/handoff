# shellcheck shell=bash
# shellcheck disable=SC2034,SC2154  # globals shared with release.sh's shell
#
# Sourced by release.sh, never run on its own. The dist branch's half of a
# release: the opt-in probe and the pre-flight that validates the dist tree
# before any commit or tag, the build step that makes the dist commit before
# anything is pushed, and the push of the dist branch and its tag.
#
# It runs in release.sh's shell, so release.sh's `set -euo pipefail` and its
# die/note helpers apply here, and these functions read and set the run's
# globals (`V`, `tag`, `mode`, `dist_on`, `acted`, `release_commit`)
# directly rather than through arguments or output.

dist_preflight() {
    # Release mode, after release_preflight and before bump_commit_tag, so a
    # refusal here leaves no commit and no tag. It runs as its own step because
    # release_preflight returns early on a first release. The tree is checked as
    # it stands at HEAD: the release commit changes .version and takes the root
    # TASK.md and TODO.md as they are on disk, so the tree prepare_dist builds
    # differs from this one in that string, and in those two files only where
    # dist.include lists them.
    dist_opted_in HEAD
    [ "$dist_on" = 1 ] || return 0
    command -v claude >/dev/null 2>&1 \
        || die "dist.include is present but claude is not on PATH; validation runs claude plugin validate --strict, accepting what dist.validate-allow lists — nothing was done"
    local tree
    tree=$(bash "$here/dist.sh" tree HEAD) \
        || die "the dist tree at HEAD was refused (see dist: lines above) — nothing was done"
    bash "$here/dist.sh" validate "$tree" HEAD \
        || die "the dist tree failed claude plugin validate --strict with what HEAD's dist.validate-allow lists accepted (see output above) — nothing was done"
}

dist_opted_in() {
    # $1 = a commit-ish. Sets dist_on: 1 when that commit carries dist.include,
    # 0 when it does not. dist.sh exits 1 for "not opted in"; any other status
    # is a failure of the probe itself, which must not read as "not opted in".
    local rc=0
    if [ ! -f "$here/dist.sh" ]; then
        # A toolkit vendored without dist.sh predates dist. Such a plugin is
        # refused if it carries dist.include, rather than released without the
        # dist branch it asked for.
        if [ -n "$(git ls-tree --full-tree "$1" -- dist.include)" ]; then
            die "$1 carries dist.include but $here/dist.sh is missing — update the toolkit"
        fi
        dist_on=0
        return
    fi
    bash "$here/dist.sh" enabled "$1" || rc=$?
    case "$rc" in
        0) dist_on=1 ;;
        1) dist_on=0 ;;
        *) die "could not read dist.include from $1 (dist.sh exit $rc) — nothing was done" ;;
    esac
}

prepare_dist() {
    # Both modes, after push_target and before move_main, so nothing is public
    # yet. Sets dist_commit and dist_landed for push_dist. Origin's dist tip
    # whose subject names this release commit is this release's dist, taken as
    # it stands with no build and no validation. Otherwise the release commit's
    # dist tree is built, validated and committed on that tip. A refusal goes
    # through dist_refused. A failed read of origin is not one: it keeps the
    # commit and the tag and names the resume.
    local tip dist_tree
    tip=$(ls_remote_sha . refs/heads/dist)
    if [ -n "$tip" ]; then
        git cat-file -e "$tip" 2>/dev/null \
            || git fetch -q origin dist \
            || {
                printf 'hint: the release commit and tag %s are kept, and this run pushed nothing.\n' "$tag" >&2
                # shellcheck disable=SC2016  # backticks are literal markdown, not command substitution
                printf '      clear what the fetch reported above, then run `just resume-release`.\n' >&2
                die "could not fetch origin's dist branch to check it"
            }
        # The message is the record of which release commit the branch was built
        # from, so a match means this release's dist already landed.
        if [ "$(git log -1 --format=%s "$tip")" = "dist v$V from $release_commit" ]; then
            dist_landed=1
            dist_commit="$tip"
            return
        fi
    fi
    dist_tree=$(bash "$here/dist.sh" tree "$release_commit") \
        || dist_refused "the dist tree for $tag was refused (see dist: lines above)"
    bash "$here/dist.sh" validate "$dist_tree" "$release_commit" \
        || dist_refused "the dist tree for $tag failed claude plugin validate --strict with what the release commit's dist.validate-allow lists accepted (see output above)"
    # Dates come from $release_commit and the parent is the branch tip.
    dist_commit=$(bash "$here/dist.sh" commit "$release_commit" "$dist_tree" "$V" ${tip:+"$tip"}) \
        || dist_refused "dist.sh could not build the dist commit for $tag"
}

dist_refused() {
    # $1 = what was refused. Release mode with HEAD still at the release commit
    # puts the repository back as it was before the bump: the tag goes, a soft
    # reset takes the branch to the previous commit (a mixed one would unstage
    # a memory pointer the release commit took, and the next run, which does
    # not stage it, would release without it), the manifests are restored as
    # rollback_bump restores them, and TASK.md and TODO.md leave the index, both
    # named always: the reset exits 0 when neither exists. A first release made
    # no commit, so only its tag goes. Resume mode, or HEAD elsewhere, undoes
    # nothing: commits may sit on the release. A step of the undo that fails
    # says what was and was not undone.
    local why="$1"
    if [ "$mode" = resume ]; then
        printf 'hint: this run undid nothing and pushed nothing. Fix what was reported above,\n' >&2
        # shellcheck disable=SC2016  # backticks are literal markdown, not command substitution
        printf '      then run `just resume-release`.\n' >&2
        die "$why"
    fi
    if [ "$(git rev-parse HEAD)" != "$release_commit" ]; then
        printf 'hint: HEAD is no longer the release commit, so nothing was undone; the commit and\n' >&2
        printf '      tag %s are local. Fix what was reported above, then resume.\n' "$tag" >&2
        die "$why — nothing was undone, nothing was pushed"
    fi
    git tag -d "$tag" >/dev/null \
        || undo_failed "$why" "nothing" "the tag, the release commit, the manifests, TASK.md and TODO.md"
    if [ "$first_release" = 0 ]; then
        git reset -q --soft HEAD~1 \
            || undo_failed "$why" "the tag" "the release commit, the manifests, TASK.md and TODO.md"
        restore_manifests \
            || undo_failed "$why" "the tag and the release commit" "the manifests, TASK.md and TODO.md"
        git --literal-pathspecs reset -q HEAD -- TASK.md TODO.md \
            || undo_failed "$why" "the tag, the release commit and the manifests" "TASK.md and TODO.md in the index"
    fi
    printf 'hint: the release commit and tag %s were undone and nothing was pushed.\n' "$tag" >&2
    printf '      Fix what was reported above, then run the same command again.\n' >&2
    die "$why"
}

undo_failed() {
    # $1 = what was refused, $2 = what the undo did, $3 = what it left.
    printf 'hint: the undo stopped. Undone: %s. Not undone: %s.\n' "$2" "$3" >&2
    die "$1, and the repository could not be put back"
}

push_dist() {
    # Publishes the commit prepare_dist made, builds nothing, as the dist branch
    # and its dist-v$V tag. It runs after push_tag and
    # before create_github_release, so the marketplace never names a ref that is
    # not on origin. The branch and the tag are separate pushes, and the tag push
    # names dist-v$V: the release-dist suite's kill points match on both.
    local dist_tag remote_dist local_dist
    dist_tag="dist-v$V"

    # Probed before anything is pushed: a dist-v$V at a sha this run would not
    # publish is refused, and never moved. Local first, then origin.
    local_dist=$(git rev-parse -q --verify "refs/tags/$dist_tag^{commit}") || local_dist=""
    remote_dist=$(ls_remote_sha . "refs/tags/$dist_tag")
    if [ -n "$local_dist" ] && [ "$local_dist" != "$dist_commit" ]; then
        die "local $dist_tag points at $local_dist, not $dist_commit — refusing to move it"
    fi
    if [ -n "$remote_dist" ] && [ "$remote_dist" != "$dist_commit" ]; then
        die "$dist_tag on origin points at $remote_dist, not $dist_commit — refusing to move a published tag"
    fi

    if [ "$dist_landed" = 1 ]; then
        note "dist: already pushed"
    else
        git push origin "$dist_commit:refs/heads/dist" || {
            printf 'hint: the release commit and tag %s are on origin; dist was not pushed.\n' "$tag" >&2
            # shellcheck disable=SC2016  # backticks are literal markdown, not command substitution
            printf '      clear what the push reported above, then run `just resume-release`.\n' >&2
            die "push of dist failed"
        }
        acted=1
        note "dist: pushed"
    fi

    if [ -z "$local_dist" ]; then
        git tag "$dist_tag" "$dist_commit"
    fi
    if [ -n "$remote_dist" ]; then
        # A tag created locally here is a local repair, and counts as an action.
        if [ -z "$local_dist" ]; then
            acted=1
        fi
        note "dist tag $dist_tag: already pushed"
        return
    fi
    git push origin "$dist_tag" || {
        printf 'hint: dist is on origin at %s; the dist tag was not pushed.\n' "$dist_commit" >&2
        # shellcheck disable=SC2016  # backticks are literal markdown, not command substitution
        printf '      clear what the push reported above, then run `just resume-release`.\n' >&2
        die "push of $dist_tag failed"
    }
    acted=1
    note "dist tag $dist_tag: pushed"
}
