begin_test "commands/debug.md exists"
assert_file_exists "commands/debug.md" && pass_test

begin_test "debug command mentions all 3 modes"
f=commands/debug.md
assert_file_exists "$f" && assert_contains "$f" "explore" && \
  assert_contains "$f" "analyze" && assert_contains "$f" "review" && pass_test

begin_test "commands/build.md exists"
assert_file_exists "commands/build.md" && pass_test

begin_test "build command references build skill"
f=commands/build.md
assert_file_exists "$f" && assert_contains "$f" "context-engine-build" && pass_test

begin_test "build command supports --resume"
assert_file_exists "commands/build.md" && \
  assert_contains "commands/build.md" "--resume" && pass_test

begin_test "commands/validate.md exists and references validate.sh"
f=commands/validate.md
assert_file_exists "$f" && \
  assert_contains "$f" "scripts/validate.sh" && pass_test
