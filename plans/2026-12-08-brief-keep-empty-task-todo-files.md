## Brief: keep TASK.md and TODO.md when cleared

2026-12-08, from a claude-plugin-dev session.

### Decisions

- My human partner's call: a cleared todo list leaves `TODO.md` in place with a
  body saying the list is empty ("Empty todo list." or similar), instead of
  removing the file. The same goes for `TASK.md` ("No current task." or
  similar).
- So the checkpoint's `clear` action, for both the task and the todo half,
  writes that placeholder rather than unlinking the file. Today `plan_task` and
  `plan_todo` in `scripts/_checkpoint_plan.py` resolve `clear` to
  `FilePlan("remove", …)` and `apply_plan` unlinks the file.

### Why

- In claude-plugin-dev, an earlier session's checkpoint cleared both halves,
  and `git status` showed ` D TASK.md` and ` D TODO.md`, uncommitted. A later
  agent found a defect that the shared rule says goes to `TODO.md`, and it
  stopped and asked instead of writing the entry. To that agent, a tracked
  file deleted in the worktree looked like someone else's pending change. Adding
  the entry meant recreating the file and overriding that change, not editing a
  list.
- A file that is present but empty keeps the next entry an ordinary edit, and
  `git status` shows a content change instead of a deletion.

### Constraints

- The loader must still not inject an empty half (FR6, retired, puts the
  emptiness rule in the loader). Under `is_empty_body` in
  `scripts/_checkpoint_lib.py`, placeholder prose counts as content, so either
  the loader recognises the placeholder, or the placeholder takes a form
  `is_empty_body` already treats as empty. An ATX heading does that: a
  `# Empty todo list` line alone would be skipped by the loader and still be
  readable by a human.
- `edit` on the todo errors when the file is absent. With the placeholder in
  place, an agent's first entry is an `edit` (or a whole write) on a file that
  exists. Decide whether `edit` replaces the placeholder or appends below it.
- The design doc states the current behaviour in FR4 to FR6
  (`docs/design.md`, "only `clear` removes the root file"). Rewrite those
  clauses in the present tense. The caller skills' copies of the checkpoint
  scripts (the port tree) need regenerating through their recipe, and
  `tests/test_checkpoint_writes.py` and `test_checkpoint_root_files.py` assert
  the removal today.

### Rejected approaches

- Leaving the removal and relying on agents to recreate `TODO.md`. That is the
  behaviour that just failed.
- Gitignoring the files. FR4 makes them plain tracked files on purpose.
