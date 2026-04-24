begin_test "fixer.md exists"
if assert_file_exists "agents/fixer.md"; then
  name=$(awk '/^name:/ {print $2; exit}' agents/fixer.md)
  assert_equal "$name" "fixer" && pass_test
fi

begin_test "fixer forbids marker removal"
assert_file_exists "agents/fixer.md" && \
  assert_contains "agents/fixer.md" "Never remove the begin/end marker" && pass_test

begin_test "fixer enforces 35-line budget"
assert_file_exists "agents/fixer.md" && \
  assert_contains "agents/fixer.md" "35" && pass_test

begin_test "fixer refuses fabrication"
assert_file_exists "agents/fixer.md" && \
  assert_contains "agents/fixer.md" "fabricat" && pass_test

begin_test "fixer pins snapshot-cp rc protocol"
assert_file_exists "agents/fixer.md" && \
  assert_contains "agents/fixer.md" "snapshot_failed" && pass_test

begin_test "fixer pins rollback-cp rc protocol"
assert_file_exists "agents/fixer.md" && \
  assert_contains "agents/fixer.md" "rollback_failed" && pass_test

begin_test "fixer scopes Bash to cp commands only"
assert_file_exists "agents/fixer.md" && \
  assert_contains "agents/fixer.md" "protocol_violation" && pass_test

begin_test "fixer logs bash_rc in error actions"
assert_file_exists "agents/fixer.md" && \
  assert_contains "agents/fixer.md" "bash_rc" && pass_test
