begin_test "INSTALL.md exists and documents flock/jq"
assert_file_exists "INSTALL.md" && \
  assert_contains "INSTALL.md" "jq" && \
  assert_contains "INSTALL.md" "flock" && pass_test

begin_test "INSTALL.md documents marketplace one-liner"
assert_file_exists "INSTALL.md" && \
  assert_contains "INSTALL.md" "plugin marketplace add" && \
  assert_contains "INSTALL.md" "context-engine@context-engine" && pass_test

begin_test "marketplace.json exists and parses"
assert_file_exists ".claude-plugin/marketplace.json" && \
  assert_json_parses ".claude-plugin/marketplace.json" && pass_test

begin_test "plugin.json declares PostToolUse hook with CLAUDE_PLUGIN_ROOT"
assert_file_exists ".claude-plugin/plugin.json" && \
  assert_json_parses ".claude-plugin/plugin.json" && \
  assert_contains ".claude-plugin/plugin.json" "PostToolUse" && \
  assert_contains ".claude-plugin/plugin.json" "CLAUDE_PLUGIN_ROOT" && \
  assert_contains ".claude-plugin/plugin.json" "post-edit-mark-stale.sh" && pass_test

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
