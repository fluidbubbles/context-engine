begin_test "writer.md exists"
if assert_file_exists "agents/writer.md"; then
  name=$(awk '/^name:/ {print $2; exit}' agents/writer.md)
  assert_equal "$name" "writer" && pass_test
fi

begin_test "writer specifies 25-35 line budget"
f=agents/writer.md
assert_file_exists "$f" && assert_contains "$f" "25" && \
  assert_contains "$f" "35" && pass_test

begin_test "writer references both marker strings"
f=agents/writer.md
assert_file_exists "$f" && \
  assert_contains "$f" "<!-- context-engine:begin" && \
  assert_contains "$f" "<!-- context-engine:end -->" && pass_test

begin_test "writer forbids removing markers during truncation"
assert_file_exists "agents/writer.md" && \
  assert_contains "agents/writer.md" "Never remove" && pass_test
