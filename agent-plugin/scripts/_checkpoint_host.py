"""The host-specific `/compact` text of the precompact closing line.

The one module a host's tree overrides: `closing_directive` takes its lead-in
and command line from here, so a host whose `/compact` differs swaps this file
and nothing else. Vibe appends the command's argument to its builtin summary
request, and agy takes the same argument.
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
