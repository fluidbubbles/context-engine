begin_test "build skill exists"
assert_file_exists "skills/context-engine-build/SKILL.md" && pass_test

begin_test "build skill describes all 5 phases"
f=skills/context-engine-build/SKILL.md
assert_file_exists "$f" && \
  assert_contains "$f" "## Phase 0" && assert_contains "$f" "## Phase 1" && \
  assert_contains "$f" "## Phase 2" && assert_contains "$f" "## Phase 3" && \
  assert_contains "$f" "## Phase 4" && pass_test

begin_test "build skill documents config injection"
assert_file_exists "skills/context-engine-build/SKILL.md" && \
  assert_contains "skills/context-engine-build/SKILL.md" "Invocation context" && pass_test

begin_test "build skill validates critic JSON with jq -e"
assert_file_exists "skills/context-engine-build/SKILL.md" && \
  assert_contains "skills/context-engine-build/SKILL.md" "jq -e" && pass_test

begin_test "build skill describes effective_max_parallel halving"
assert_file_exists "skills/context-engine-build/SKILL.md" && \
  assert_contains "skills/context-engine-build/SKILL.md" "effective_max_parallel" && pass_test

begin_test "build skill backs up CLAUDE.md before merge"
assert_file_exists "skills/context-engine-build/SKILL.md" && \
  assert_contains "skills/context-engine-build/SKILL.md" "backups/" && pass_test

begin_test "build skill handles malformed config.json"
assert_file_exists "skills/context-engine-build/SKILL.md" && \
  assert_contains "skills/context-engine-build/SKILL.md" "malformed config" && pass_test

begin_test "build skill has phase-3 round-resume rule"
assert_file_exists "skills/context-engine-build/SKILL.md" && \
  assert_contains "skills/context-engine-build/SKILL.md" ".phase3_round" && pass_test

begin_test "build skill validates fix_log action (rollback_failed FATAL)"
f=skills/context-engine-build/SKILL.md
assert_file_exists "$f" && \
  assert_contains "$f" "rollback_failed" && \
  assert_contains "$f" ".phase3.failed" && pass_test

begin_test "build skill handles aborted / protocol_violation / malformed"
f=skills/context-engine-build/SKILL.md
assert_file_exists "$f" && \
  assert_contains "$f" "aborted" && \
  assert_contains "$f" "protocol_violation" && \
  assert_contains "$f" "malformed" && pass_test

begin_test "build skill reads .meta.failed in round selection"
f=skills/context-engine-build/SKILL.md
assert_file_exists "$f" && \
  assert_contains "$f" "fixes/<slug>.meta.failed" && \
  assert_contains "$f" "critiques/<slug>-round<N-1>.meta.failed" && pass_test

begin_test "build skill aggregates unscored modules in finalize"
f=skills/context-engine-build/SKILL.md
assert_file_exists "$f" && \
  assert_contains "$f" "Modules unscored" && \
  assert_contains "$f" "unscored > 0" && pass_test

begin_test "build skill uses printf (not heredoc) for .phase3.failed JSON"
f=skills/context-engine-build/SKILL.md
# Pin R6's specific regression tag (`<<JSON`). Widening to a generic
# `<<-?[A-Z]+` would catch more alternative tags but also matches the
# anti-example comment at SKILL.md:263-265 ("neither <<EOF nor <<-EOF
# works reliably") which is itself a maintenance breadcrumb. A proper
# widen requires structural filtering (skip #-prefixed lines) — out
# of scope for this helper; the column-0 terminator + space-indent
# mismatch makes a heredoc regression self-defeating at skill-run
# time, so the narrow pin is sufficient. Uses assert_not_* helper
# so a future match emits via fail_test (not silent chain break).
assert_file_exists "$f" && \
  assert_not_contains "$f" "<<JSON" && \
  assert_contains "$f" "printf '%s" && pass_test

begin_test "build skill Preflight refuses resume on stale .phase3.failed"
f=skills/context-engine-build/SKILL.md
# Pin the abort as CONCRETE bash with explicit exit 3 — not prose.
# Prior rounds found that prose-only "abort with" is translated into
# `return 1` or `exit 1` by implementers, colliding with the
# exit-1=skipped convention and hiding FATAL state from CI wrappers.
assert_file_exists "$f" && \
  assert_contains "$f" "<run_dir>/.phase3.failed" && \
  assert_contains "$f" "hit Phase 3 FATAL" && \
  assert_contains "$f" 'if [ -e "$run_dir/.phase3.failed" ]; then' && \
  assert_contains "$f" "exit 3" && pass_test

begin_test "build skill clears stale fixes/.meta.failed on success"
f=skills/context-engine-build/SKILL.md
assert_file_exists "$f" && \
  assert_contains "$f" "rm -f <run_dir>/fixes/<slug>.meta.failed" && pass_test

begin_test "build skill frontmatter declares .phase3.failed control-flow-relevant"
f=skills/context-engine-build/SKILL.md
assert_file_exists "$f" && \
  assert_contains "$f" ".phase3.failed (aborts at Preflight on resume)" && pass_test

begin_test "build skill has clear-on-recovery for meta.failed markers"
f=skills/context-engine-build/SKILL.md
assert_file_exists "$f" && \
  assert_contains "$f" "Clear-on-recovery" && \
  assert_contains "$f" "jq -e '.passing == true'" && pass_test

begin_test "build skill documents clear-on-recovery fail-closed on rc=5"
f=skills/context-engine-build/SKILL.md
# The `jq -e` rc=5-on-malformed-JSON behavior is load-bearing: a switch
# to `jq '.passing' | grep -q true` would flip the fallthrough and
# silently ship corrupted drafts. Pin the rationale so the next
# maintainer reading "simplify this jq" finds the reason not to.
assert_file_exists "$f" && \
  assert_contains "$f" "rc=5" && \
  assert_contains "$f" "fail-closed" && \
  assert_contains "$f" "malformed critique cannot attest" && pass_test

begin_test "build skill checks printf rc on .phase3.failed write"
f=skills/context-engine-build/SKILL.md
assert_file_exists "$f" && \
  assert_contains "$f" "if ! printf" && \
  assert_contains "$f" "marker write also failed" && pass_test

begin_test "build skill uses explicit if for jq_err (not [ -n ] &&)"
f=skills/context-engine-build/SKILL.md
assert_file_exists "$f" && \
  assert_contains "$f" 'if [ -n "$jq_err" ]' && pass_test

begin_test "build skill Preflight abort message mentions .phase3_round<N>.done"
f=skills/context-engine-build/SKILL.md
assert_file_exists "$f" && \
  assert_contains "$f" ".phase3_round<N>.done" && pass_test

begin_test "build skill guards fixes/.meta.failed write (bash 3.2 safe)"
f=skills/context-engine-build/SKILL.md
# Negative regex matches only BARE `if ! {` at line-start (possibly indented)
# with nothing trailing — the actual regression form. The prose at SKILL.md:200
# and :285 contains backtick-quoted examples like `if ! { ... } > path; then`
# (with trailing text) which this pattern does NOT match, so it correctly
# flags code regressions without tripping on documentation-of-the-failure.
# R10 found this test silently evaporating because the prior broader grep
# matched those prose examples — see framework's _check_prev_resolved for
# the harness-level safety net that now catches such evaporation.
assert_file_exists "$f" && \
  assert_not_matches_regex "$f" '^[[:space:]]*if ! \{[[:space:]]*$' && \
  assert_contains "$f" "} > <run_dir>/fixes/<slug>.meta.failed || {" && \
  assert_contains "$f" "silently pass next round's selection predicate" && pass_test

begin_test "build skill Phase 4 backup gated on mkdir+cp rc"
f=skills/context-engine-build/SKILL.md
assert_file_exists "$f" && \
  assert_contains "$f" "mkdir -p <run_dir>/backups" && \
  assert_contains "$f" "refusing merge (non-destructive invariant)" && pass_test

begin_test "build skill touch .phaseN.done has rc WARN"
f=skills/context-engine-build/SKILL.md
assert_file_exists "$f" && \
  assert_contains "$f" "touch <run_dir>/.phase1.done ||" && \
  assert_contains "$f" "touch <run_dir>/.phase2.done ||" && \
  assert_contains "$f" "touch <run_dir>/.phase3_round<N>.done ||" && \
  assert_contains "$f" "touch <run_dir>/.phase4.done ||" && pass_test

begin_test "build skill Phase 3 entry stale-remove has rc discipline"
f=skills/context-engine-build/SKILL.md
assert_file_exists "$f" && \
  assert_contains "$f" "rm -f <run_dir>/.phase3.failed 2>/dev/null" && \
  assert_contains "$f" "stale .phase3.failed at Phase 3 entry" && pass_test

begin_test "build skill clear-on-recovery warns on critiques residual too"
f=skills/context-engine-build/SKILL.md
assert_file_exists "$f" && \
  assert_contains "$f" "residual_crit=" && \
  assert_contains "$f" "finalize will spuriously flag as unscored" && pass_test

begin_test "build skill critic meta.failed write has rc discipline (bash 3.2 safe)"
f=skills/context-engine-build/SKILL.md
assert_file_exists "$f" && \
  assert_contains "$f" "error: critic JSON malformed after retry" && \
  assert_contains "$f" "may silently drop from next round's selection predicate" && \
  assert_contains "$f" "} > <run_dir>/critiques/<slug>-round<N>.meta.failed || {" && pass_test

begin_test "build skill Phase 0 entry stale-remove has rc discipline"
f=skills/context-engine-build/SKILL.md
assert_file_exists "$f" && \
  assert_contains "$f" "rm -f <run_dir>/.phase0.failed 2>/dev/null" && \
  assert_contains "$f" "stale .phase0.failed at Phase 0 entry" && pass_test

begin_test "build skill Preflight creates run_dir with rc gate"
f=skills/context-engine-build/SKILL.md
assert_file_exists "$f" && \
  assert_contains "$f" 'mkdir -p "$run_dir/analyses"' && \
  assert_contains "$f" "FATAL: cannot create run_dir" && pass_test

begin_test "build skill Preflight jq -s config merge has explicit rc"
f=skills/context-engine-build/SKILL.md
assert_file_exists "$f" && \
  assert_contains "$f" 'if ! config=$(jq -s' && \
  assert_contains "$f" "ERROR: malformed config" && pass_test

begin_test "build skill Finalize writes have rc discipline"
f=skills/context-engine-build/SKILL.md
assert_file_exists "$f" && \
  assert_contains "$f" "> <run_dir>/report.md || {" && \
  assert_contains "$f" "> <target_repo>/.context-engine/index.json || {" && \
  assert_contains "$f" "> <run_dir>/merge_report.json || {" && pass_test
