## Model-managed context compaction

- Before a context-intensive phase, call `get_context_remaining`. Treat broad repository investigation, multi-file implementation, extensive testing, and multi-agent work as context-intensive.
- Compact only when the remaining window cannot fit the next phase with a 20–30% safety margin. Reaching a fixed percentage or merely finishing a phase is not enough.
- Keep one checkpoint outside the indexed worktree. Resolve its path once with `git rev-parse --path-format=absolute --git-path codex-checkpoints/<thread-id>.md`.
- Use Markdown with YAML front matter containing `schema: codex-checkpoint/v1`, `thread_id`, `workspace`, `updated_at`, `status`, `phase`, `branch`, `head`, and exactly one executable `next` action.
- The checkpoint body contains `Goal`, `Values and invariants`, `Decisions`, `Evidence`, `Work state`, `Agents and roles`, `Risks and open questions`, and `Resume protocol`. Store conclusions and verifiable evidence, never private reasoning, secrets, tokens, or large raw logs.
- Update the checkpoint after each material block, after a decision or risk changes, and immediately before compacting. Record user changes separately from agent changes and record every active subagent with its role and status.
- Immediately before `compact_context`, call `get_context_remaining` again and send a visible message containing exact used/remaining tokens and percentages, why the next phase will not fit safely, the completed phase, the next phase, the checkpoint path, and its `next` action.
- Do not compact in the middle of an unsaved diagnosis, edit, or verification step.
- After compaction, first read the checkpoint completely and recheck mutable state such as Git status, branch, HEAD, processes, files, and subagents.
- Before further state-changing work, send a visible 3–5 step continuation plan, name continuing subagents and expected results, state the first action, and define completion for the resumed phase.
- On completion, mark the checkpoint `complete`. Remove it only after results and remaining constraints are preserved in durable project artifacts or the final response.
