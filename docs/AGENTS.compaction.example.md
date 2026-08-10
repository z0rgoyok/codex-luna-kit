## Memory across context windows

- For any task that may outlive the current context window, immediately load and fully read the personal `manage-context-handoff` skill. After every context-window transition, repeat this as the first action: the earlier reading does not count, and no substantive or state-changing action is allowed before the new reading finishes.
- If the skill has not yet been loaded and fully read in the current window, do so before any checkpoint edit, before model-initiated compact, and before completing a long task.

Keep the complete checkpoint, phase-boundary, compaction, CodeGraph-resume-query, recovery, and completion procedure in the skill. Do not duplicate it in `AGENTS.md`.
