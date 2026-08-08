## Task state and compact management

- Before starting a context-intensive phase, call `get_context_remaining` and estimate the size of the nearest indivisible phase from a concrete plan: the number of files, expected tool calls, checks, and subagent work. Context-intensive phases include broad repository investigation, multi-file implementation, prolonged diagnostics, large-scale testing, and multi-agent work.
- Call compact only when the remaining window cannot fit the entire nearest indivisible phase plus a reserve for completing it, verifying the result, updating the checkpoint, and sending the mandatory pre-compact message. Use 5–10% of the full window as a reserve guideline, with a minimum of 15,000 tokens and, for large windows, usually no more than 25,000 unless the phase's specific risks require more.
- If the expected phase and reserve fit, execute it without compacting first and reassess the remaining context after the next completed material block. Split a divisible phase into such blocks and estimate only the nearest block, not the whole remaining task.
- Completing a stage, reaching a fixed percentage, or making an unsupported estimate of high future consumption is not, by itself, a reason to compact.
- Before every model-initiated compact, first send a separate visible message to the user in `commentary`. This is a hard precondition: do not call compact until the message has been sent.
- Immediately before that message, call `get_context_remaining` again so the values are current. In the message, state briefly and concretely:
  - the exact number and percentage of context tokens used and remaining;
  - why compaction is required now and why the next phase will not fit with a safe reserve;
  - which material phase has been completed;
  - which phase will be performed after compaction;
  - that the checkpoint has been updated, where it is located, and which `next` action work will resume from.
- Phrases such as "the context has grown large," "it is better to compact early," or "just in case" are not sufficient justification. Tie the reason to the expected size and risks of the specific next phase, and tie the size estimate to the listed actions and checks.
- Do not call compact in the middle of unfinished diagnostics, code changes, or verification until you have saved the exact observations, changed files, command results, and a safe continuation point.

### Checkpoint

- For a task that may survive a context-window transition, keep exactly one checkpoint file in Git metadata, outside the indexed worktree. When creating it for the first time, obtain its absolute path with `git rev-parse --path-format=absolute --git-path codex-checkpoints/<thread-id>.md`. Save the selected path and do not compute it again after changing the current directory, branch, or worktree. Do not add the checkpoint to the index or use it as project documentation.
- The checkpoint format is Markdown with YAML front matter. The front matter must contain:
  - `schema: codex-checkpoint/v1`;
  - `thread_id`;
  - `workspace`;
  - `updated_at`;
  - `status`;
  - `phase`;
  - `branch`;
  - `head`;
  - exactly one concrete, executable next action in `next`.
- The checkpoint body must contain these sections:
  - `Goal`;
  - `Values and invariants`;
  - `Decisions`;
  - `Evidence`;
  - `Work state`;
  - `Agents and roles`;
  - `Risks and open questions`;
  - `Resume protocol`.
- Mark significant entries with stable identifiers: `V-*`, `D-*`, `E-*`, `W-*`, `A-*`, and `R-*`. New information must update or explicitly supersede existing entries instead of creating another retelling of the task history.
- Store only the information required to resume correctly:
  - the goal and completion criteria;
  - the user's values, requirements, and constraints;
  - decisions and a brief rationale for each;
  - verifiable evidence with references to files, commands, and external sources;
  - a map of relevant files and symbols;
  - changed files and the worktree state;
  - the agent's changes separately from the user's pre-existing changes;
  - verification results and exact material errors;
  - hypotheses that were ruled out;
  - subagent composition, roles, and unfinished obligations;
  - open risks;
  - the exact continuation point.
- For every spawned subagent, create an `A-*` entry and record its thread or agent ID, role, assigned scope, model and effort when known, context mode (`fork` or clean), current status, expected result, and the action to take after receiving that result. For a completed subagent, store a concise outcome and final status.
- Immediately before compacting, reconcile `Agents and roles` with the actual subagent state. Explicitly record every subagent that is active, awaiting a response, or must be reused. After compaction, do not start duplicates until you have checked their state.
- Do not store internal reasoning traces, repeated messages, full raw tool output, secrets, tokens, or data that is not needed to resume. For large logs, store the path, the command used to obtain them, and a concise result.
- Update the checkpoint:
  - after a completed material block;
  - after a decision, invariant, or risk changes;
  - before moving to another major phase when the task is already long;
  - immediately before compacting.
- Before compacting, verify that:
  - `next` can be executed without the chat history;
  - the goal and completion criteria have not changed unnoticed;
  - `branch`, `head`, and the worktree state are recorded explicitly;
  - the user's changes and the agent's changes are distinguishable;
  - unfinished work and the exact evidence needed to continue have been saved;
  - the next phase will not require repeating completed investigation.

### After compact

- After a context-window transition, first read the checkpoint completely.
- Then recheck every mutable fact: `git status`, the current branch, `HEAD`, the worktree, processes, created files, and relevant external state. Treat saved mutable facts as hypotheses until they have been reverified.
- After reading the checkpoint and performing the minimum read-only state verification, but before any substantive action or state-changing tool call, send a separate visible message to the user in `commentary`. This is a hard precondition for continuing after compact.
- In the post-compact message, state:
  - that the window transition is complete and which goal and phase have resumed;
  - a short, high-level plan of three to five steps for the current post-compact session;
  - which subagents are continuing, their roles, and the results expected from them;
  - the concrete action that continuation starts from;
  - the result that will mark this session or phase complete.
- The plan must match `next`, must not redefine the saved goal, and must not repeat completed work. Before publishing the plan, only reading the checkpoint and performing the required read-only checks of current state are allowed.
- If necessary, reread the current repository instructions and the directly affected files. Continue from `next` without repeating completed work.
- If the checkpoint conflicts with the current repository or external state, record the discrepancy as new evidence or a new risk and adjust `next`.

### Completion

- When the task is actually complete, set `status: complete` and record the final verification results, commit and push state, and remaining limitations.
- Delete the checkpoint only after the result, verification, and material limitations have been preserved in permanent task artifacts or in the final response delivered to the user.
