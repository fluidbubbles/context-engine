begin_test "INSTALL.md exists and mentions stdin JSON"
f=INSTALL.md
assert_file_exists "$f" && assert_contains "$f" "stdin" && pass_test

begin_test "INSTALL.md documents flock/jq requirements"
assert_file_exists "INSTALL.md" && \
  assert_contains "INSTALL.md" "jq" && \
  assert_contains "INSTALL.md" "flock" && pass_test

begin_test "settings-snippet.json parses"
assert_file_exists "hooks/settings-snippet.json" && \
  assert_json_parses "hooks/settings-snippet.json" && pass_test

begin_test "run_fixture.sh is executable"
assert_file_exists "tests/lib/run_fixture.sh" && \
  assert_executable "tests/lib/run_fixture.sh" && pass_test

begin_test "stale-human fixture has contradiction"
f=tests/fixtures/stale-human/src/config/CLAUDE.md
g=tests/fixtures/stale-human/src/config/settings.py
assert_file_exists "$f" && assert_file_exists "$g" && \
  assert_contains "$f" "8080" && assert_contains "$g" "9090" && pass_test

begin_test "E2E runner is gated off by default"
out=$(bash tests/lib/run_fixture.sh tests/fixtures/tiny-repo 2>&1 || true)
echo "$out" | grep -q "SKIP" && pass_test || fail_test "E2E not gated: $out"
