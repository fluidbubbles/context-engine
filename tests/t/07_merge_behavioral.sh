begin_test "scripts/merge.sh exists and is executable"
assert_file_exists "scripts/merge.sh" && assert_executable "scripts/merge.sh" && pass_test

normalize() { sed 's/generated=[^ >]*/generated=NORM/' "$1"; }

run_merge_scenario() {
  local scenario="$1"
  local dir="tests/fixtures/merge-scenarios/$scenario"
  local sandbox; sandbox=$(mktemp -d)
  # A fake run_dir so merge.sh can emit refusal notes when needed
  local fake_run_dir; fake_run_dir=$(mktemp -d)
  # Copy before/ contents (if any) into sandbox
  cp -r "$dir/before/." "$sandbox/" 2>/dev/null || true
  local target="$sandbox/CLAUDE.md"
  bash scripts/merge.sh "$target" "$dir/draft.md" "$fake_run_dir"
  local rc=$?
  echo "$rc $sandbox $target $fake_run_dir"
}

# Case A
begin_test "merge case A: no existing file -> create"
read -r rc sandbox target rundir <<< "$(run_merge_scenario case_a_no_file)"
expected="tests/fixtures/merge-scenarios/case_a_no_file/expected/CLAUDE.md"
actual=$(mktemp); norm_exp=$(mktemp)
normalize "$target" > "$actual"
normalize "$expected" > "$norm_exp"
if [ "$rc" = 0 ] && cmp -s "$actual" "$norm_exp"; then pass_test
else fail_test "case A: rc=$rc, diff: $(diff "$actual" "$norm_exp" | head -10)"
fi

# Case B
begin_test "merge case B: existing markers -> byte-verbatim preserve prefix/suffix"
read -r rc sandbox target rundir <<< "$(run_merge_scenario case_b_has_markers)"
expected="tests/fixtures/merge-scenarios/case_b_has_markers/expected/CLAUDE.md"
actual=$(mktemp); norm_exp=$(mktemp)
normalize "$target" > "$actual"; normalize "$expected" > "$norm_exp"
if [ "$rc" = 0 ] && cmp -s "$actual" "$norm_exp"; then pass_test
else fail_test "case B: rc=$rc"
fi

# Case C
begin_test "merge case C: no markers -> append with one blank line"
read -r rc sandbox target rundir <<< "$(run_merge_scenario case_c_no_markers)"
expected="tests/fixtures/merge-scenarios/case_c_no_markers/expected/CLAUDE.md"
actual=$(mktemp); norm_exp=$(mktemp)
normalize "$target" > "$actual"; normalize "$expected" > "$norm_exp"
if [ "$rc" = 0 ] && cmp -s "$actual" "$norm_exp"; then pass_test
else fail_test "case C: rc=$rc"
fi

# Case D — two malformed variants. Branch-specific count canaries prove the
# refusal fired for the correct reason (not just that some refusal happened).
for variant_spec in "case_d_unclosed_block:begin=1 end=0" \
                    "case_d_duplicate_markers:begin=2 end=2"; do
  variant="${variant_spec%%:*}"
  expected_counts="${variant_spec#*:}"
  begin_test "merge case D ($variant): refuse, no modification, log ($expected_counts)"
  dir="tests/fixtures/merge-scenarios/$variant"
  sandbox=$(mktemp -d); fake_run_dir=$(mktemp -d)
  cp "$dir/before/CLAUDE.md" "$sandbox/CLAUDE.md"
  orig_hash=$(shasum "$sandbox/CLAUDE.md" | awk '{print $1}')
  bash scripts/merge.sh "$sandbox/CLAUDE.md" "$dir/draft.md" "$fake_run_dir"
  rc=$?
  post_hash=$(shasum "$sandbox/CLAUDE.md" | awk '{print $1}')
  if [ "$rc" != 0 ] \
     && [ "$orig_hash" = "$post_hash" ] \
     && [ -f "$fake_run_dir/merge_refusals.md" ] \
     && grep -q "refused_at:" "$fake_run_dir/merge_refusals.md" \
     && grep -qF -- "$expected_counts" "$fake_run_dir/merge_refusals.md"; then
    pass_test
  else
    fail_test "case D ($variant): rc=$rc, hash_same=$([ "$orig_hash" = "$post_hash" ] && echo y || echo n), refusal_log=$([ -f "$fake_run_dir/merge_refusals.md" ] && echo y || echo n), counts_match=$(grep -qF -- "$expected_counts" "$fake_run_dir/merge_refusals.md" 2>/dev/null && echo y || echo n)"
  fi
done

# Case E — idempotency
begin_test "merge case E: second run -> byte-identical (modulo timestamp)"
dir="tests/fixtures/merge-scenarios/case_e_idempotent"
sandbox=$(mktemp -d); fake_run_dir=$(mktemp -d)
cp "$dir/before/CLAUDE.md" "$sandbox/CLAUDE.md"
bash scripts/merge.sh "$sandbox/CLAUDE.md" "$dir/draft.md" "$fake_run_dir"
first=$(mktemp); normalize "$sandbox/CLAUDE.md" > "$first"
bash scripts/merge.sh "$sandbox/CLAUDE.md" "$dir/draft.md" "$fake_run_dir"
second=$(mktemp); normalize "$sandbox/CLAUDE.md" > "$second"
cmp -s "$first" "$second" && pass_test || fail_test "case E: not idempotent"

# Behavioral line-budget test — the canonical draft itself must fit budget
begin_test "canonical merge draft respects 25-35 line budget"
d="tests/fixtures/merge-scenarios/case_a_no_file/draft.md"
n=$(awk '/<!-- context-engine:begin/,/<!-- context-engine:end -->/' "$d" | wc -l | tr -d ' ')
if [ "$n" -ge 25 ] && [ "$n" -le 35 ]; then pass_test
else fail_test "canonical draft has $n lines (expected 25..35)"
fi
