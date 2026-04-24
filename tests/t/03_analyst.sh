begin_test "analyst.md exists"
if assert_file_exists "agents/analyst.md"; then
  name=$(awk '/^name:/ {print $2; exit}' agents/analyst.md)
  assert_equal "$name" "analyst" && pass_test
fi

begin_test "analyst has all five question headings"
f=agents/analyst.md
ok=1
for q in "does this module" "modification patterns" "silent failures" "cross-module" "tribal knowledge"; do
  grep -qF "$q" "$f" 2>/dev/null || { fail_test "missing: $q"; ok=0; break; }
done
[ "$ok" = 1 ] && pass_test

begin_test "analyst requires every evidence path to exist"
assert_file_exists "agents/analyst.md" && \
  assert_contains "agents/analyst.md" "Every file path in your output must exist" && pass_test

begin_test "analyst has Invocation context"
assert_file_exists "agents/analyst.md" && \
  assert_contains "agents/analyst.md" "## Invocation context" && pass_test
