# shellcheck shell=bash
# shellcheck disable=SC2034,SC2154  # globals shared with release.sh's shell
#
# Sourced by release.sh, never run on its own. The plugin-repo half of
# publishing: the version commit and tag, each push but the dist branch's, and
# the GitHub release, every outward step probed before it is taken.
#
# It runs in release.sh's shell, so release.sh's `set -euo pipefail` and its
# die/note helpers apply here, and these functions read and set the run's
# globals (`V`, `tag`, `dist_on`, `acted`, `branch`) directly rather
# than through arguments or output.

bump_commit_tag() {
    if [ "$first_release" = 1 ]; then
        # The manifest already holds $V — a first release publishes it as-is, so
        # there is nothing to rewrite and nothing to commit. Tag HEAD, which
        # common_preflight has already established is on main or dev and clean
        # but for its exemptions; with no commit to take them, a dirty TASK.md
        # or TODO.md stays dirty for the next one.
        git tag -a "$tag" -m "Release $V"
        acted=1
        note "tag: $tag created locally (manifest already at $V)"
        return
    fi
    local prev
    prev=$(jq -r .version "$manifest")
    write_version "$manifest" || rollback_bump "$prev" "could not write $manifest"
    git add "$manifest" || rollback_bump "$prev" "could not stage $manifest"
    extra_manifests_write || rollback_bump "$prev" "could not write the extra manifests"
    # The handoff files clean_pathspecs exempts in the plugin repo ride this
    # commit as they are on disk: present, their content; absent, deleted. The
    # list is every one that differs from HEAD on disk or in the index, and an
    # untracked one git does not ignore. `update-index --add --remove` stages
    # what the disk holds whatever the index held before — a staged blob the
    # worktree since put back, a `git rm`, a `git rm --cached` of an ignored
    # file — where `git add` of a path neither on disk nor in the index fails.
    local handoff=() p
    while IFS= read -r -d '' p; do
        handoff+=("$p")
    done < <(git diff -z --name-only HEAD -- ':(literal)TASK.md' ':(literal)TODO.md'
             git diff -z --name-only --cached HEAD -- ':(literal)TASK.md' ':(literal)TODO.md'
             git ls-files -z -o --exclude-standard -- ':(literal)TASK.md' ':(literal)TODO.md')
    if [ "${#handoff[@]}" -gt 0 ]; then
        git update-index --add --remove -- "${handoff[@]}" \
            || rollback_bump "$prev" "could not stage the handoff files" "${handoff[@]}"
    fi
    # A consumer's pre-commit hook can refuse this commit. Dying here with the
    # bump written and staged strands it: nothing committed, nothing tagged, and
    # a dirty manifest that then blocks BOTH a re-run and --resume on
    # common_preflight's "uncommitted changes" — which names neither the gate nor
    # the leftover. rollback_bump puts the manifest back, so satisfying the gate
    # and re-running is the whole recovery.
    git commit -m "release: $V" \
        || rollback_bump "$prev" "commit gate refused the release commit" "${handoff[@]+"${handoff[@]}"}"
    git tag -a "$tag" -m "Release $V"
    acted=1
    note "manifest + tag: $tag created locally"
}

write_version() {
    # $1 = a JSON manifest. Sets its .version to $V. Each step is tested
    # explicitly, for both callers run it on the left of an `||`. The
    # manifest is read by redirection and rewritten in place through the file, so
    # a path starting with "-" is no option and its mode and exec bit survive.
    local out
    out=$(jq --arg v "$V" '.version = $v' < "$1") || return 1
    printf '%s\n' "$out" > "$1"
}

rollback_bump() {
    # $1=the version the manifest held, $2=the error to die with, rest=the
    # handoff paths bump_commit_tag staged. Restores the manifest from HEAD and
    # unstages those paths back to HEAD in the index, whatever was staged in
    # them before the run; their content on disk is untouched. Nothing is
    # committed or tagged yet, so the tree is clean but for its exemptions and
    # the same command runs again.
    local prev="$1" why="$2"
    shift 2
    restore_manifests
    [ "$#" -eq 0 ] || git reset -q HEAD -- "$@"
    printf 'hint: the manifest was rolled back to %s and nothing was tagged.\n' "$prev" >&2
    printf '      fix what was reported above, then run the same command again.\n' >&2
    die "$why"
}

restore_manifests() {
    # Puts the main manifest and the extra ones back to HEAD, in the index and
    # on disk. Shared by rollback_bump and the dist step's undo.
    git --literal-pathspecs checkout HEAD -- "$manifest" ${extra_manifests[@]+"${extra_manifests[@]}"}
}

ls_remote_sha() {
    # $1 = a repo directory, $2 = a full ref name. Prints that ref's sha on the
    # repo's origin, and nothing when origin does not have it.
    #
    # Captured whole and trimmed with a parameter expansion rather than piped
    # into `cut`: a pipeline reports cut's status, and cut succeeds on the empty
    # input a failed `ls-remote` hands it — so without `set -o pipefail` a
    # network or auth failure would read as "the ref is not on origin", which is
    # the answer each caller below treats as licence to act. push_tag is the
    # sharp one: absence there is what lets it push, so a misread would walk
    # straight past the refusal that keeps a published tag from being moved.
    # pipefail does cover this today. Not depending on that is the point; a
    # `set -o` line is easy to lose and nothing here would say so.
    #
    # Every caller is a publishing step, which runs after the local commit and
    # tag exist, so a failed read is a release stopped midway and the hint can
    # always point at resume.
    local line
    line=$(git -C "$1" ls-remote origin "$2") || {
        printf 'hint: reading origin failed, so nothing was pushed by this step. clear what\n' >&2
        # shellcheck disable=SC2016  # backticks are literal markdown, not command substitution
        printf '      ls-remote reported above, then run `just resume-release`, which probes\n' >&2
        printf '      each step again and does only what is missing.\n' >&2
        die "git ls-remote origin $2 failed in $1"
    }
    printf '%s' "${line%%$'\t'*}"
}

push_target() {
    # Both modes, after published_tags_check and before move_main. Reads
    # origin's main and sets push_commit, the commit main is moved to and
    # pushed: the release commit while origin's main is inside it; HEAD once
    # origin's main has moved past it and HEAD holds both, which is the merge
    # the refusal below names. The tag fixes the release's content, so all
    # publishing needs is the release commit inside the main that is pushed;
    # what HEAD carries beyond it lands on main with the merge. remote_head is
    # left for push_branch.
    push_commit="$release_commit"
    remote_head=$(ls_remote_sha . "refs/heads/$main_branch")
    [ -n "$remote_head" ] || return 0
    git cat-file -e "$remote_head" 2>/dev/null \
        || git fetch -q --no-tags origin "$main_branch" \
        || die "could not fetch origin's $main_branch to check it — nothing was pushed"
    if git merge-base --is-ancestor "$release_commit" "$remote_head" \
        || git merge-base --is-ancestor "$remote_head" "$release_commit"; then
        return
    fi
    if git merge-base --is-ancestor "$remote_head" HEAD; then
        push_commit=$(git rev-parse HEAD)
        return
    fi
    # Refused before move_main and before any push, so no pre-push hook runs on
    # a push that cannot land. The merge the hint names reads origin/<main>,
    # which the probe above leaves stale whenever the object was already here.
    git fetch -q --no-tags origin "+refs/heads/$main_branch:refs/remotes/origin/$main_branch" \
        || die "could not fetch origin's $main_branch — nothing was pushed"
    printf "hint: origin's %s has commits %s lacks, and nothing is public yet. Merge them\n" "$main_branch" "$tag" >&2
    printf '      into %s, then finish the release:\n' "$branch" >&2
    printf '      git merge origin/%s\n' "$main_branch" >&2
    printf '      just resume-release\n' >&2
    die "release $tag not pushed: origin's $main_branch has commits $branch lacks"
}

published_tags_check() {
    # Both modes, after the release commit exists and before push_target.
    # push_tag and push_dist refuse a release tag origin holds at another sha,
    # but only once main is pushed, and main would then carry a release that is
    # not the one origin's tag names. The same refusal here leaves nothing
    # pushed, and comes before push_target's merge hint: another clone's release
    # is not this one to merge. A tag origin holds at the local sha is a
    # resume's, and passes; one absent locally is left to push_dist, which
    # creates it.
    local tags=("$tag") t local_sha remote_sha
    if [ "$dist_on" = 1 ]; then
        tags+=("dist-v$V")
    fi
    for t in "${tags[@]}"; do
        local_sha=$(git rev-parse -q --verify "refs/tags/$t") || continue
        remote_sha=$(ls_remote_sha . "refs/tags/$t")
        if [ -n "$remote_sha" ] && [ "$remote_sha" != "$local_sha" ]; then
            die "$t on origin points at $remote_sha, not $local_sha — refusing to publish it; nothing was pushed"
        fi
    done
}

move_main() {
    # Both modes, after push_target and before push_branch. Brings local main to
    # push_commit when it lacks it, as a fast-forward: a non-fast-forward fetch
    # is refused, so main is never rewound. Nothing is pushed here. A clone with
    # no local main gets it created by the same fetch; probing an absent ref
    # with merge-base would print a git `fatal:`.
    local verb="moved to" fetch_out what="$tag"
    [ "$push_commit" = "$release_commit" ] || what="$branch"
    if ! git rev-parse -q --verify "refs/heads/$main_branch" >/dev/null; then
        verb="created at"
    elif git merge-base --is-ancestor "$push_commit" "refs/heads/$main_branch"; then
        return
    fi
    # Not `-q`: it silences git's `[rejected] … (non-fast-forward)` line, which
    # the hint below sends the reader to. Captured so a success prints nothing.
    # shellcheck disable=SC2016  # backticks are literal markdown, not command substitution
    fetch_out=$(git fetch . "$push_commit:refs/heads/$main_branch" 2>&1) || {
        printf '%s\n' "$fetch_out" >&2
        printf 'hint: local %s cannot fast-forward to %s; nothing was pushed.\n' "$main_branch" "$what" >&2
        printf '      clear what git reported above, then run `just resume-release`.\n' >&2
        die "could not move $main_branch to $what — nothing was pushed"
    }
    acted=1
    note "branch $main_branch: $verb $what"
}

push_branch() {
    # Pushes push_commit to main unless origin's main, as push_target read it,
    # already contains the release commit. The push names a commit, never the
    # branch: from dev at the release commit, later dev commits are not
    # published; once HEAD is the merge of a moved origin main, every commit
    # HEAD holds past the release commit is.
    if [ -n "$remote_head" ] && git merge-base --is-ancestor "$release_commit" "$remote_head"; then
        note "branch $main_branch: already pushed"
        return
    fi
    # A consumer's pre-push hook can refuse this. gitlore's publishes every
    # memory store before the parent push and refuses when one diverged, and the
    # window it opens is human-paced: the release commit's own approval round
    # sits inside it. The commit and the tag are already local, so the recovery
    # is resume — never an amend re-pinning the gitlink at the merged memory.
    # The gitlink a release commit records is always an ancestor of memory's
    # `live` or `live` itself (each merge takes the pending commit as its second
    # parent), and a push of `live` publishes every ancestor — so nothing needs
    # the tagged commit to name the merge, and the tag is never rewritten.
    # shellcheck disable=SC2016  # backticks are literal markdown, not command substitution
    git push origin "$push_commit:refs/heads/$main_branch" || {
        printf 'hint: the release commit and tag %s are local; nothing was pushed.\n' "$tag" >&2
        printf '      clear what the push reported above, then run `just resume-release`.\n' >&2
        printf '      gitlore refuses the push while a memory store is diverged: `/gitlore:resolve`\n' >&2
        printf '      in Claude Code clears it. Repeat the pair if the push is refused again.\n' >&2
        die "push of $main_branch failed"
    }
    acted=1
    # Name the revision uploaded, not just the branch: a commit made after it
    # stays local, and a bare "pushed" reads as if it went too.
    local subject
    subject=$(git log -1 --format=%s "$push_commit")
    [ "${#subject}" -le 60 ] || subject="${subject:0:59}…"
    note "branch $main_branch: pushed $(git rev-parse --short "$push_commit") $subject ($(git log -1 --format=%cr "$push_commit"))"
}

push_tag() {
    local remote_tag local_tag
    remote_tag=$(ls_remote_sha . "refs/tags/$tag")
    local_tag=$(git rev-parse "$tag")
    if [ -n "$remote_tag" ]; then
        # Never move a published tag: a mismatch means it was reused, which no
        # recovery should paper over.
        [ "$remote_tag" = "$local_tag" ] \
            || die "$tag on origin points at $remote_tag, not $local_tag — refusing to move a published tag"
        note "github tag $tag: already pushed"
        return
    fi
    git push origin "$tag"
    acted=1
    note "github tag $tag: pushed"
}

create_github_release() {
    if gh release view "$tag" >/dev/null 2>&1; then
        note "github release $tag: already created"
        return
    fi
    gh release create "$tag" --title "Release $V" --generate-notes
    acted=1
    note "github release $tag: created"
}
