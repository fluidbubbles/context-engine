---
name: context-engine-refresh
description: |
  Use when the user runs /context:refresh — re-analyzes only modules
  marked stale in <target_repo>/.context-engine/staleness.json.
  Appends a line to <target_repo>/.context-engine/scheduled_refresh.log
  on every exit path so cron-fired refreshes have a failure-reporting
  path.
---

# context-engine: Refresh Orchestration

## Preflight

1. Resolve `target_repo` (arg or pwd). Verify `.context-engine/` exists.
   If not, print "this repo has no context-engine run yet — use
   /context:build first" and exit 0.
2. Load config (same as build skill, same malformed-config handling).
3. Define a function `log_exit <exit_code> <summary>` that appends
   `<ISO>|exit_code=<N>|modules_refreshed=<M>|<summary>` to
   `<target_repo>/.context-engine/scheduled_refresh.log`. Ensure every
   exit path in this skill calls log_exit.

## Select modules

1. Read `staleness.json`.
2. For each module with `touched_count >= 1`:
   - If it exists in the most recent `runs/<ts>/module_list.json`, mark
     for refresh.
   - If it doesn't exist (new dir), mark for full treatment.
3. If the refresh list is empty: log_exit 0 "no stale modules" and
   exit 0.

## Run

Create a new `runs/<ts>/`. Copy prior-run `module_list.json` to preserve
slugs. Then run phases 1–4 only on selected modules (Phase 0 explorer
re-scan is OPTIONAL — only needed if the selection included "new dir"
entries). Merge writes only the selected modules' CLAUDE.md; others
untouched.

After merge: for each refreshed module, reset `touched_since: []`,
`touched_count: 0`, `last_refresh: <now>` in `staleness.json`.

## Output

Print:
- Stale modules found: N
- Modules refreshed: M
- Modules skipped (still failing after 3 rounds): K

Exit non-zero if any selected module failed all 3 rounds. log_exit with
the outcome.
