begin_test "scripts/validate.sh exists and is executable"
assert_file_exists "scripts/validate.sh" && \
  assert_executable "scripts/validate.sh" && pass_test

begin_test "validate passes on clean fixture"
tmpdir=$(mktemp -d)
cp -r tests/fixtures/validate-scenarios/clean/. "$tmpdir/"
if bash scripts/validate.sh "$tmpdir" >/dev/null 2>&1; then pass_test
else fail_test "validate rejected clean fixture"
fi
rm -rf "$tmpdir"

begin_test "validate fails on broken path"
tmpdir=$(mktemp -d)
cp -r tests/fixtures/validate-scenarios/broken-path/. "$tmpdir/"
if ! bash scripts/validate.sh "$tmpdir" >/dev/null 2>&1; then
  grep -q "broken path" "$tmpdir/.context-engine/validate.json" && pass_test \
    || fail_test "broken path not in report"
else
  fail_test "validate missed broken path"
fi
rm -rf "$tmpdir"

begin_test "validate exits 2 on empty repo (no runs, no CLAUDE.md)"
tmpdir=$(mktemp -d)
set +e
bash scripts/validate.sh "$tmpdir" 2>/dev/null
rc=$?
set -e
[ "$rc" = 2 ] && pass_test || fail_test "expected exit 2, got $rc"
rm -rf "$tmpdir"

begin_test "validate emits valid JSON report"
tmpdir=$(mktemp -d)
cp -r tests/fixtures/validate-scenarios/clean/. "$tmpdir/"
bash scripts/validate.sh "$tmpdir" >/dev/null 2>&1 || true
jq empty "$tmpdir/.context-engine/validate.json" && pass_test \
  || fail_test "validate.json not valid JSON"
rm -rf "$tmpdir"

begin_test "validate tolerates compass with no backticks (grep rc=1 path)"
tmpdir=$(mktemp -d)
cp -r tests/fixtures/validate-scenarios/no-backticks/. "$tmpdir/"
if bash scripts/validate.sh "$tmpdir" >/dev/null 2>&1; then
  jq -e '.violations | length == 0' "$tmpdir/.context-engine/validate.json" >/dev/null \
    && pass_test || fail_test "validate reported violations on a valid no-backticks compass"
else
  fail_test "validate rejected a compass with no backtick-quoted paths"
fi
rm -rf "$tmpdir"
