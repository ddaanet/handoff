"""The Codex value of the host seam: the bare `/compact` and the escalation.

The build writes this module over the shared `_checkpoint_host.py` in each
generated skill. Codex's `/compact` takes no argument, so the line is the bare
command; the frame reaches the compacted session through the SessionStart hook,
which a direction would only duplicate. Codex's `workspace-write` sandbox mounts
the project's `.git` read-only, so a commit fails there unless it runs
escalated, and the agent asks for that only when told: the memory directive and
the commit act carry the sentence that tells it, after their commit instruction.
"""

COMPACT_LEAD = (
    "Once everything above is done, end on one line, the command the user"
    " types to compact:"
)

COMPACT_COMMAND = "`/compact`"

COMMIT_ESCALATION = (
    "The commit writes the project .git, which your sandbox mounts read-only,"
    " so run it with escalated permissions."
)
