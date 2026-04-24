---
name: context-engine-build
description: |
  Use when the user runs /context:build — orchestrates the full 5-stage
  context-engine pipeline end-to-end with a 3-round critic loop.
  Dispatches explorer, analysts, writers, critics, fixers via the Agent
  tool; shells out to scripts/merge.sh for the final merge. Writes
  phase-complete markers to support resume. .phase0.failed (aborts
  during Phase 0 execution if the re-run produces an identical failure
  key) and .phase3.failed (aborts at Preflight on resume) are both
  control-flow-relevant — other phase failures are observed through
  missing .phaseN.done + run report.
---

# context-engine: Build Orchestration

Activate when `/context:build` is invoked.

## Inputs (from command)

- `target_repo` — absolute path (default: pwd)
- `resume_ts` — optional ISO timestamp of a run dir to resume

## Preflight

1. Resolve `target_repo`. Verify it's a directory.
2. Check `<target_repo>/.context-engine/scheduled_refresh.log`:
   if the most recent line ends with `exit_code=<nonzero>` AND is
   newer than any completed run in `runs/`, print a loud warning before
   starting.
3. Load config with explicit rc capture — silent jq failure here
   would cascade into every later phase with no root-cause signal:
   ```bash
   default_cfg="${CLAUDE_PLUGIN_ROOT}/config.default.json"
   user_cfg="<target_repo>/.context-engine/config.json"
   if [ -f "$user_cfg" ]; then
     if ! config=$(jq -s '.[0] * .[1]' "$default_cfg" "$user_cfg" 2>/tmp/ce_jq_err); then
       echo "ERROR: malformed config at $user_cfg: $(cat /tmp/ce_jq_err). Fix the file and re-run." >&2
       rm -f /tmp/ce_jq_err
       exit 2
     fi
     rm -f /tmp/ce_jq_err
   else
     config=$(cat "$default_cfg") || { echo "FATAL: cannot read $default_cfg" >&2; exit 3; }
   fi
   ```
   Do NOT attempt to continue with defaults when `$user_cfg` is
   present-but-malformed — that would be surprising silent behavior.
4. Initialize in-skill state: `effective_max_parallel = config.max_parallel`.
5. If `resume_ts` is given:
   - `run_dir = <target_repo>/.context-engine/runs/<resume_ts>/`
   - Verify existence. If not, abort with exit 2 (user-fixable: wrong
     timestamp).
   - **Refuse to resume a run left in Phase 3 FATAL.** The abort must
     be an explicit `exit 3` so a CI/retry wrapper can distinguish
     "manual intervention required" (exit 3) from "nothing to do"
     (exit 0) or "user fix needed" (exit 2). Prose-only direction
     would leave the exit code under-specified and prior implementers
     have chosen `return 1` under ambiguity — which collides with the
     "skipped" convention:
     ```bash
     if [ -e "$run_dir/.phase3.failed" ]; then
       echo "FATAL: previous run hit Phase 3 FATAL (fixer rollback_failed left a draft in an inconsistent state)." >&2
       echo "  Inspect $run_dir/.phase3.failed, then either:" >&2
       echo "    (a) delete the run dir to start fresh, OR" >&2
       echo "    (b) delete BOTH .phase3.failed AND every .phase3_round<N>.done marker" >&2
       echo "        (forces critic to re-evaluate the corrupted draft from round 1 —" >&2
       echo "         no guarantee of convergence, but won't ship corruption)." >&2
       echo "  Deleting only .phase3.failed would keep the round markers intact and" >&2
       echo "  resume at the NEXT round — skipping re-critique of the corrupted" >&2
       echo "  draft — shipping a partially-fixed compass. Silently bypassing" >&2
       echo "  this marker entirely is the worst option." >&2
       exit 3
     fi
     ```
   - Scan `.phaseN.done` / `.phase3_round<N>.done` markers:
     - If `.phase4.done` exists: nothing to do. Print summary.
     - Else resume at lowest N with no matching `.done` marker.
6. Otherwise: create the fresh run directory. Any subsequent touch /
   write in later phases depends on this directory existing and being
   writable, so the creation must be rc-gated — a silent failure here
   would cascade into confusing per-marker WARN spam in later phases.
   ```bash
   ts=$(date -u +%Y%m%dT%H%M%SZ)
   run_dir=<target_repo>/.context-engine/runs/$ts
   mkdir -p "$run_dir/analyses" "$run_dir/drafts" "$run_dir/critiques" "$run_dir/fixes" "$run_dir/backups" || {
     echo "FATAL: cannot create run_dir at $run_dir (EACCES? disk?)" >&2
     exit 3
   }
   phase=0
   ```

### Invocation context (all subagent dispatches)

Every `Agent` call in this skill appends this header block to the
agent's own prompt:

```
## Invocation context

target_repo: <abs path>
run_dir: <abs path>
module: <JSON or null>
analysis_path: <path or null>
draft_path: <path or null>
critique_path: <path or null>
fix_log_path: <path or null>
output_path: <path or null>
round: <1/2/3 or null>
config: <JSON object with effective_max_parallel substituted for max_parallel>
```

The skill re-serializes the `config` JSON before every wave, substituting
the current `effective_max_parallel`.

## Phase 0 — Explorer

If phase <= 0:

1. **Remove any stale `<run_dir>/.phase0.failed` first.** Phase 0 owns
   its failure marker. Symmetric with Phase 3 entry's stale-remove.
   ```bash
   rm -f <run_dir>/.phase0.failed 2>/dev/null
   if [ -e <run_dir>/.phase0.failed ]; then
     echo "WARN: stale .phase0.failed at Phase 0 entry could not be removed (EACCES?); identical-re-failure check may misfire" >&2
   fi
   ```
2. Use the Agent tool to invoke `explorer` with target_repo + run_dir +
   config.
3. Wait.
4. If `.phase0.failed` now exists:
   - Read its JSON; if identical to a previous run's failure (same
     error key), abort with a "this run fails identically; delete the
     run dir and investigate" message.
   - Otherwise abort with the error.
5. Else if `.phase0.done` exists: proceed. If `module_list.total_modules`
   is 0, print "no qualifying modules" and exit cleanly.

## Phase 1 — Analysts (parallel waves)

If phase <= 1:

For each module in `module_list.json` without an existing
`<run_dir>/analyses/<slug>.json`: use the Agent tool to invoke `analyst`
with that module. Dispatch in waves of `effective_max_parallel`. If a
wave returns rate-limit errors, halve `effective_max_parallel` (floor 1)
and re-dispatch the failed entries; re-serialize config before next wave.

After all waves:
```bash
touch <run_dir>/.phase1.done || {
  echo "WARN: could not write .phase1.done marker (resume may re-run Phase 1 — token cost)" >&2
}
```
Any module without an analysis file after two attempts is logged in
the run report but does NOT abort.

## Phase 2 — Writers (parallel waves)

If phase <= 2: for each analysis without a matching draft, dispatch
`writer`. Then:
```bash
touch <run_dir>/.phase2.done || {
  echo "WARN: could not write .phase2.done marker (resume may re-run Phase 2 — token cost)" >&2
}
```

## Phase 3 — Critic loop (3 rounds with fixer)

**Round-resume rule:** if `.phase3_round<N>.done` exists for N in {1,2},
start at round `N+1`. If `.phase3_round3.done` exists, skip Phase 3.

**Stale-marker cleanup at Phase 3 entry:** remove any stale
`<run_dir>/.phase3.failed` — symmetric to Phase 0's stale-remove at
the `.phase0.failed` path. A fresh run starts clean; the Preflight
resume-check already refused to enter Phase 3 if a prior `.phase3.failed`
was present without explicit human intervention.

```bash
rm -f <run_dir>/.phase3.failed 2>/dev/null
if [ -e <run_dir>/.phase3.failed ]; then
  echo "WARN: stale .phase3.failed at Phase 3 entry could not be removed (EACCES?); a future resume Preflight will falsely abort" >&2
fi
```

For round in [resume_round, 2, 3]:

1. Build the "needs-critique" list:
   - Round 1: every module in `module_list.json`.
   - Rounds 2–3: include module `<slug>` if ANY of these hold:
     - `<run_dir>/critiques/<slug>-round<N-1>.json` exists with
       `passing: false`
     - `<run_dir>/critiques/<slug>-round<N-1>.meta.failed` exists
       (previous round's critic emitted unparseable JSON)
     - `<run_dir>/fixes/<slug>.meta.failed` exists (fixer aborted,
       hit a protocol violation, or emitted a malformed fix_log)
   The two `.meta.failed` predicates are load-bearing: without them,
   a module whose fixer refused to run silently drops out of later
   rounds and never gets a compass.

2. Dispatch `critic` in parallel waves with `round=<N>`.

3. **After each critic write, validate JSON:**
   ```bash
   jq -e '.slug, .round, .scored_at, .average, .passing,
          .scores.accuracy, .scores.actionability,
          .scores.conciseness, .scores.non_obvious,
          .issues, .human_content_flags' <critique_path> > /dev/null
   ```
   If this fails: retry the critic once. On second failure, write
   `.meta.failed` with rc discipline. We use `{ ... } > path || { }`
   (NOT the "if-not" form with redirect) because bash 3.2 — the macOS
   default shell — does not invert rc from a redirect-failure under
   negation, making the "if-not" form silently inert. Silent write-failure
   here would leave the next-round selection predicate without a
   `.meta.failed` signal for this module, which — combined with a
   malformed critique file — could cause the module to silently
   fall out of later rounds:
   ```bash
   {
     printf 'error: critic JSON malformed after retry\n'
     printf 'jq_err: %s\n' "$jq_err"
     printf 'failed_at: <ISO-8601>\n'
   } > <run_dir>/critiques/<slug>-round<N>.meta.failed || {
     echo "ERROR: could not write critiques/<slug>-round<N>.meta.failed — module may silently drop from next round's selection predicate (disk/EACCES?)" >&2
   }
   ```
   Treat the module as `unscored` for this round.

   **Clear-on-recovery.** If this round's critic returned
   `passing: true` for module `<slug>`, clear every stale
   `.meta.failed` marker left over from prior rounds — otherwise
   step 1's selection predicate re-includes the module next round
   AND the finalize aggregator reports it as unscored AND the exit
   code is spuriously non-zero on a successful run:

   ```bash
   if jq -e '.passing == true' <critique_path> > /dev/null 2>&1; then
     # Module recovered — purge stale markers from prior failed rounds.
     rm -f <run_dir>/fixes/<slug>.meta.failed 2>/dev/null
     rm -f <run_dir>/critiques/<slug>-round*.meta.failed 2>/dev/null
     # Check BOTH residual sides: fixes/ and critiques/ glob. Either
     # surviving marker causes finalize aggregator to pollute unscored
     # bucket AND spurious non-zero exit.
     residual_crit=$(ls <run_dir>/critiques/<slug>-round*.meta.failed 2>/dev/null)
     if [ -e <run_dir>/fixes/<slug>.meta.failed ] || [ -n "$residual_crit" ]; then
       echo "WARN: stale meta.failed for <slug> could not be removed (EACCES?) — finalize will spuriously flag as unscored" >&2
     fi
   fi
   ```

   **Note on fail-closed semantics.** `jq -e` returns rc=5 when the
   critique file is malformed JSON. The `if` evaluates false, the
   clear block is SKIPPED, and the `.meta.failed` written at step 3
   persists. Next round's selection predicate (step 1) re-includes
   the module against the unmutated draft, and finalize aggregates
   it as unscored. This is the intended fail-closed behavior — a
   malformed critique cannot attest to module recovery, so defaulting
   to "not recovered" is correct. Do NOT switch to `jq '.passing'
   | grep -q true` or similar — those patterns change the rc=5
   fallthrough semantics and would silently ship corrupted drafts.

4. Dispatch `fixer` for each module whose round-N critique has
   `passing: false`.

5. **After each fixer write, validate the fix_log action.** The fixer
   emits distinct error-action values for snapshot/rollback/protocol
   failures; the orchestrator must observe them — prompt-level
   discipline alone is not load-bearing. Placeholders like `<slug>` /
   `<run_dir>` are substituted by the skill at runtime (same pattern
   as Phase 0's `.phase0.failed` path). Shell-variable `$action` /
   `$jq_err` are locals within the snippet.

   ```bash
   jq_err=""
   action=$(jq -r '.action // "completed"' <fix_log_path> 2>/dev/null) || {
     # jq failed — capture stderr for diagnosis before falling back.
     jq_err=$(jq . <fix_log_path> 2>&1 >/dev/null || true)
     action="malformed"
   }
   case "$action" in
     rollback_failed)
       # Draft is in an inconsistent state (partial fixes applied, no
       # valid snapshot to restore). Phase 4 must NOT merge this draft.
       # Write a durable .phase3.failed marker symmetric to .phase0.failed.
       # Use printf (not heredoc) — heredoc terminators must be at
       # column 0 (<<-EOF strips only leading tabs; this file indents
       # with spaces, so neither <<EOF nor <<-EOF works reliably).
       # Capture the write rc: if .phase3.failed fails to land, a
       # subsequent resume would silently bypass the FATAL state and
       # Phase 4 would merge corruption.
       if ! printf '%s\n' '{"slug": "<slug>", "round": <N>, "reason": "fixer rollback_failed", "failed_at": "<ISO-8601>", "draft_state": "inconsistent"}' \
         > <run_dir>/.phase3.failed; then
         echo "FATAL: fixer rollback_failed on <slug> AND the .phase3.failed marker write also failed (disk full / EACCES). Manually create <run_dir>/.phase3.failed before any resume attempt." >&2
         exit 3
       fi
       echo "FATAL: fixer rollback_failed on <slug> — draft corrupted, human review required" >&2
       exit 3
       ;;
     aborted|protocol_violation|malformed)
       # Fixer refused to run OR produced an unparseable log. Mark
       # module unscored for this round; next round re-critiques
       # against the unmutated draft. Record the action + jq stderr
       # (if any) so the finalize step can aggregate + surface.
       # Use explicit `if` rather than `[ -n "$x" ] && ...` — the
       # latter returns rc=1 when $x is empty, which would fail the
       # whole block under `set -e`. Use `{ } > path || { }` (NOT
       # the "if-not" form with brace-group redirect) — bash 3.2
       # (macOS default) does not invert rc from redirect-failure
       # under negation, making that form silently inert. The
       # `|| { }` form is correct
       # on both bash 3.2 and bash 4+.
       {
         printf 'action: %s\n' "$action"
         if [ -n "$jq_err" ]; then
           printf 'jq_err: %s\n' "$jq_err"
         fi
         printf 'failed_at: %s\n' "<ISO-8601>"
       } > <run_dir>/fixes/<slug>.meta.failed || {
         echo "ERROR: could not write fixes/<slug>.meta.failed for action=$action — module will silently pass next round's selection predicate (disk/EACCES?)" >&2
       }
       ;;
     *)
       # Defense-in-depth; the clear-on-recovery block (under the
       # `jq -e '.passing == true'` guard above) is primary.
       rm -f <run_dir>/fixes/<slug>.meta.failed 2>/dev/null
       if [ -e <run_dir>/fixes/<slug>.meta.failed ]; then
         echo "WARN: stale fixes/<slug>.meta.failed could not be removed (EACCES?) — finalize will spuriously flag as unscored" >&2
       fi
       ;;
   esac
   ```

6. Write the round marker with rc discipline:
   ```bash
   touch <run_dir>/.phase3_round<N>.done || {
     echo "WARN: could not write .phase3_round<N>.done — a future resume will re-run round <N> (token cost)" >&2
   }
   ```

7. If all unresolved modules are now passing, break early.

After round 3: any module still `passing: false` is **skipped at merge
time** — no CLAUDE.md change for it. v1 has one tier; low-quality
modules get no compass. Log these in the run report.

## Phase 4 — Merge (bash, deterministic)

If phase <= 4:

For each module with a final `passing: true`:

1. `target_path = <target_repo>/<module.path>/CLAUDE.md`
2. **Back up existing file** (if any). The backups dir is the
   non-destructive invariant's concrete form — merge MUST be gated
   on backup success, else a silent `cp -p` failure would let merge.sh
   mutate `CLAUDE.md` with no recovery path.
   ```bash
   mkdir -p <run_dir>/backups || {
     echo "FATAL: cannot create <run_dir>/backups/ — refusing merge (non-destructive invariant)" >&2
     exit 3
   }
   if [ -f <target_path> ]; then
     cp -p <target_path> <run_dir>/backups/<slug>.CLAUDE.md.bak || {
       echo "FATAL: backup of <target_path> failed — refusing merge (non-destructive invariant)" >&2
       exit 3
     }
   fi
   ```
3. Invoke:
   ```bash
   bash "${CLAUDE_PLUGIN_ROOT}/scripts/merge.sh" "$target_path" "$draft_path" "$run_dir" 2>&1
   ```
4. Capture combined output (merge.sh emits `merge: case_a/b/c` on
   stderr; the `2>&1` above folds stderr into stdout for capture) and
   exit code:
   - 0 — record `case` in merge_report.json
   - 2 — merge refused (Case D malformed). Record as refusal, leave
     backup. User inspects `<run_dir>/merge_refusals.md`.
   - Other non-zero — abort Phase 4 with a clear error.
5. Skip modules with `passing: false` — leave any existing CLAUDE.md
   alone. Record as `skipped`.

6. Write `<run_dir>/merge_report.json` with rc discipline (this feeds
   the Finalize report; silent loss leaves the user with no case
   breakdown):
   ```bash
   jq -n --arg ts "<ISO-8601>" '{merged_at:$ts, modules_merged:5, modules_skipped:1,
     modules_refused:0, cases:{A:3,B:1,C:1}, details:[]}' \
     > <run_dir>/merge_report.json || {
     echo "WARN: could not write merge_report.json — Finalize will produce a degraded report with no case breakdown" >&2
   }
   ```
   Shape:
   ```json
   {
     "merged_at": "<ISO-8601>",
     "modules_merged": 5,
     "modules_skipped": 1,
     "modules_refused": 0,
     "cases": {"A": 3, "B": 1, "C": 1},
     "details": [...]
   }
   ```

Write the phase marker:
```bash
touch <run_dir>/.phase4.done || {
  echo "WARN: could not write .phase4.done — a future resume may re-run merge (idempotent if drafts+backups intact, but wastes work)" >&2
}
```

## Finalize

1. Write `<run_dir>/report.md` (user-facing post-mortem — silent
   write-failure here deprives the operator of the only durable
   record of unscored modules, refusals, and merge-case breakdown):
   ```bash
   {
     # ... compose report content ...
     echo "# Run Report"
     echo "Coverage: ..."
   } > <run_dir>/report.md || {
     echo "WARN: could not write <run_dir>/report.md — the stdout summary (the 'Print to user' block below) is now the only post-mortem record" >&2
   }
   ```
   Content summarizes:
   - Coverage: modules_merged / total_modules
   - Average critic score (final round)
   - Modules skipped (never merged due to failing critic after 3 rounds)
   - Modules refused (Case D — malformed existing CLAUDE.md)
   - **Modules unscored** — aggregate every `<run_dir>/fixes/*.meta.failed`
     and `<run_dir>/critiques/*-round*.meta.failed` into a per-module
     section with slug + reason bucket (`critic_malformed` /
     `fixer_aborted` / `fixer_protocol_violation` / `fixer_malformed`
     / `fixer_rollback_failed` if `.phase3.failed` exists). These
     modules have no compass and no user-visible explanation unless
     the report surfaces them.
   - Merge case breakdown

2. Write `<target_repo>/.context-engine/index.json` from analyses
   (imports_from / consumed_by pairs — lightweight cross-module graph
   consumed by the next `/context:build` run):
   ```bash
   jq -n '{imports_from:{}, consumed_by:{}}' \
     > <target_repo>/.context-engine/index.json || {
     echo "WARN: could not write index.json — next /context:build invocation will lack the cross-module graph" >&2
   }
   ```
3. Print to user:
   - run_dir path
   - Coverage + average score
   - Count of skipped / refused modules (loud if > 0)
   - Path to report.md

Exit non-zero if refusals > 0 OR unscored > 0 OR (skipped / total) > 0.3.

## Error handling summary

| Failure | Response |
|---|---|
| Phase 0 crash | `.phase0.failed` written; abort. Identical re-failure on resume → abort with investigate message |
| Subagent crash elsewhere | retry once; then log in run report; continue |
| Malformed critic JSON | retry once; then write `critiques/<slug>-round<N>.meta.failed`; next round includes this module |
| Fixer `rollback_failed` | FATAL — write `.phase3.failed`; abort Phase 3 with exit 3 |
| Fixer `aborted` / `protocol_violation` / malformed fix_log | write `fixes/<slug>.meta.failed` with action + jq stderr; next round re-critiques against unmutated draft; finalize aggregates into report |
| Rate-limit during wave | halve `effective_max_parallel`, retry remaining entries |
| merge.sh exit 2 (Case D) | record refusal; leave backup; surface to user |
| merge.sh other non-zero | abort Phase 4 |
| Malformed target config.json | abort preflight with exit 2 + clear message |

The **non-destructive invariant**: backups/ captures every pre-merge
state. A broken run never leaves the repo worse than before.
