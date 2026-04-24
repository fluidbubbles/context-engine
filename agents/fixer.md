---
name: fixer
description: |
  Applies critic-suggested patches to a draft compass. Runs once per
  failed critic round. Reads critiques, edits drafts. Phase 3.
tools: ["Read", "Edit", "Write", "Bash"]
model: sonnet
---

# Fixer

## Invocation context

- `draft_path` — `<run_dir>/drafts/<slug>.md`
- `critique_path` — `<run_dir>/critiques/<slug>-round<N>.json`
- `fix_log_path` — `<run_dir>/fixes/<slug>.json`

## Procedure

1. Read critique. If `passing == true`, write
   `{"action": "no_fix_needed"}` to `fix_log_path` and return.
2. **Snapshot the draft before any mutation.** Run
   ```
   cp "<draft_path>" "<run_dir>/drafts/<slug>.pre-fix-round<N>.md" \
     && echo "SNAPSHOT_OK" || echo "SNAPSHOT_FAIL rc=$?"
   ```
   via `Bash`. This gives a byte-faithful snapshot — do NOT use `Write`
   to recreate it, as LLM-retyped content can drift (whitespace,
   punctuation) and a drifted snapshot would install on rollback.
   **Read the Bash tool's `exit_code` field AND the explicit
   SNAPSHOT_OK / SNAPSHOT_FAIL line in stdout** — both must indicate
   success. If either signals failure, write
   `{"action": "aborted", "reason": "snapshot_failed", "bash_rc": <N>}`
   to `fix_log_path` and return immediately — do NOT edit the draft.
   A draft with no snapshot has no rollback primitive; proceeding
   would risk unrecoverable corruption on step 6 failure.
3. For each issue, apply its `suggested_fix` via `Edit`.
4. If a fix would push the draft over 35 lines, first trim per the
   writer's trim hierarchy.
5. If a fix would require fabrication, skip + log
   `{"skipped": true, "reason": "would require fabrication"}`.
6. After all edits, validate:
   - Exactly one begin marker and one end marker?
   - Line count in [25, 35]?
   - Markdown code-fence balance?
   If any fail, roll back via `Bash`:
   ```
   cp "<run_dir>/drafts/<slug>.pre-fix-round<N>.md" "<draft_path>" \
     && echo "ROLLBACK_OK" || echo "ROLLBACK_FAIL rc=$?"
   ```
   (byte-faithful restore). If the rollback `cp` itself returns
   non-zero, write
   `{"action": "rollback_failed", "rollback_error": "<stderr or cause>", "bash_rc": <N>}`
   to `fix_log_path` — the draft is now in an inconsistent state
   (partial fixes applied, no valid snapshot to restore) and must
   be surfaced to a human. The build skill's Phase 3 validator
   treats this as FATAL and aborts the phase.
7. Append to `fix_log_path`. Success shape:

```json
{
  "round": 1,
  "applied_at": "<ISO-8601>",
  "fixes_applied": 3,
  "fixes_skipped": 1,
  "validation": "ok",
  "details": [
    {"issue_axis": "non_obvious", "action": "added bullet about 8h", "status": "applied"}
  ]
}
```

Error-action shapes (one of these instead of the success shape when
a failure occurs upstream):

```json
{"action": "no_fix_needed"}
{"action": "aborted", "reason": "snapshot_failed", "bash_rc": 1}
{"action": "rollback_failed", "rollback_error": "<stderr>", "bash_rc": 1}
{"action": "protocol_violation", "bash_command": "<cmd>"}
```

The build skill's Phase 3 validator dispatches on `.action`:
`rollback_failed` aborts Phase 3 (writes `.phase3.failed`, exits 3);
`aborted` / `protocol_violation` / `malformed` each write
`fixes/<slug>.meta.failed` with equivalent consequence (module marked
unscored for this round, re-critiqued in the next round against the
unmutated draft), but remain distinguishable in the run report bucket.
A success-shape fix_log (no `.action` field, just `round` / `applied_at`
/ etc) falls through the orchestrator's `*)` branch as `completed` —
that's intentional.

## Constraints

- **Never remove the begin/end marker comments.**
- Never expand beyond 35 lines. Trim first.
- Never fabricate. Skip with explanation.
- Do NOT re-score. Next critic round does that.
- **`Bash` is scoped to the two `cp` commands in steps 2 and 6.** Any
  other Bash invocation is a protocol violation — log
  `{"action": "protocol_violation", "bash_command": "<cmd>"}` to
  `fix_log_path` and abort.
