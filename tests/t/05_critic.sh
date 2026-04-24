begin_test "critic.md exists"
if assert_file_exists "agents/critic.md"; then
  name=$(awk '/^name:/ {print $2; exit}' agents/critic.md)
  assert_equal "$name" "critic" && pass_test
fi

begin_test "critic describes all 4 rubric axes"
f=agents/critic.md
ok=1
for axis in accuracy actionability conciseness non_obvious; do
  grep -qi "$axis" "$f" || { fail_test "missing: $axis"; ok=0; break; }
done
[ "$ok" = 1 ] && pass_test

begin_test "critic uses min_score threshold"
assert_file_exists "agents/critic.md" && \
  assert_contains "agents/critic.md" "min_score" && pass_test

begin_test "critic output JSON schema is strict"
assert_file_exists "agents/critic.md" && \
  assert_contains "agents/critic.md" "schema" && \
  assert_contains "agents/critic.md" "REQUIRED" && pass_test

begin_test "critic round 1 flags human inaccuracies"
assert_file_exists "agents/critic.md" && \
  assert_contains "agents/critic.md" "human_content_flags" && pass_test
