"""The host-specific texts of the checkpoint's directives.

The one module a host's tree overrides: `closing_directive` takes the precompact
closing line's lead-in and command from here, and the memory directive and the
commit act carry `COMMIT_ESCALATION` after their commit instruction, so a host
that differs swaps this file and nothing else. This is the shared value: a
`/compact` taking a direction, which Vibe appends to its builtin summary request
and agy takes the same way, and no escalation sentence. A host whose `/compact`
takes none, or whose sandbox keeps the commit from writing `.git`, such as
Codex, ships its own module in its place.
"""

COMPACT_LEAD = (
    "Once everything above is done, end on one line, the command the user"
    " pastes to compact:"
)

# The argument of the pasted /compact. One line, no backticks.
COMPACT_DIRECTION = (
    "TASK.md and TODO.md survive this compaction on disk and are the task"
    " frame: do not reproduce them. State the current task and its next action"
    " as the conversation now stands, and say the next turn first reads TASK.md"
    " and TODO.md from disk."
)

# The command is the code span alone, so it is copied paste-ready.
COMPACT_COMMAND = f"`/compact {COMPACT_DIRECTION}`"

# Appended to the memory directive and the commit act when not empty.
COMMIT_ESCALATION = ""
