## Model-managed context compaction

- Before a context-intensive phase, call `get_context_remaining` and estimate the nearest indivisible phase from a concrete plan: files to inspect or change, expected tool calls, verification, and subagent work. Treat broad repository investigation, multi-file implementation, extensive testing, and multi-agent work as context-intensive.
- Compact only when the remaining window cannot fit both the entire nearest indivisible phase and a reserve for completing it, verifying the result, updating the checkpoint, and sending the required pre-compaction message. Use 5–10% of the full window as a reference reserve, with a minimum of 15K tokens and, for large windows, normally a maximum of 25K unless concrete phase risks justify more.
- If the expected phase and reserve fit, perform the phase without compacting first and reassess after the next completed material block. Split a divisible phase into material blocks and estimate only the nearest block, not the entire remaining task.
- Finishing a phase, reaching a fixed percentage, or making an unsupported estimate of high future usage is not by itself a reason to compact.
- Keep one checkpoint outside the indexed worktree. Resolve its path once with `git rev-parse --path-format=absolute --git-path codex-checkpoints/<thread-id>.md`.
- Use Markdown with YAML front matter containing `schema: codex-checkpoint/v1`, `thread_id`, `workspace`, `updated_at`, `status`, `phase`, `branch`, `head`, and exactly one executable `next` action.
- The checkpoint body contains `Goal`, `Values and invariants`, `Decisions`, `Evidence`, `Work state`, `Agents and roles`, `Risks and open questions`, and `Resume protocol`. Store conclusions and verifiable evidence, never private reasoning, secrets, tokens, or large raw logs.
- Update the checkpoint after each material block, after a decision or risk changes, and immediately before compacting. Record user changes separately from agent changes and record every active subagent with its role and status.
- Immediately before `compact_context`, call `get_context_remaining` again and send a visible message containing exact used/remaining tokens and percentages, why the next phase will not fit safely, the completed phase, the next phase, the checkpoint path, and its `next` action.
- Do not compact in the middle of an unsaved diagnosis, edit, or verification step.
- After compaction, first read the checkpoint completely and recheck mutable state such as Git status, branch, HEAD, processes, files, and subagents.
- Before further state-changing work, send a visible 3–5 step continuation plan, name continuing subagents and expected results, state the first action, and define completion for the resumed phase.
- On completion, mark the checkpoint `complete`. Remove it only after results and remaining constraints are preserved in durable project artifacts or the final response.
