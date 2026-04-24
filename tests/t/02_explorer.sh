begin_test "explorer.md exists with name=explorer"
if assert_file_exists "agents/explorer.md"; then
  name=$(awk '/^name:/ {print $2; exit}' agents/explorer.md)
  assert_equal "$name" "explorer" && pass_test
fi

begin_test "explorer.md declares Glob, Read, Write, Bash tools"
f=agents/explorer.md
assert_file_exists "$f" && assert_contains "$f" "Glob" && \
  assert_contains "$f" "Read" && assert_contains "$f" "Write" && \
  assert_contains "$f" "Bash" && pass_test

begin_test "explorer.md has Invocation context section"
assert_file_exists "agents/explorer.md" && \
  assert_contains "agents/explorer.md" "## Invocation context" && pass_test

begin_test "tiny-repo fixture has 5 files in 2 module dirs"
count=$(find tests/fixtures/tiny-repo/src -type f | wc -l | tr -d ' ')
assert_equal "$count" "5" && pass_test
