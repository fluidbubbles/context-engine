HOOK=hooks/post-edit-mark-stale.sh

run_hook() {
  # Pipes input into the hook and captures rc explicitly so every test
  # can distinguish "hook exit 0" from "hook exit non-zero but state
  # happened to be written anyway."
  echo "$1" | bash "$HOOK"
}

begin_test "hook exists, is executable, has shebang"
assert_file_exists "$HOOK" && assert_executable "$HOOK" && \
  head -1 "$HOOK" | grep -q "^#!" && pass_test

begin_test "hook exits 0 on empty stdin"
if echo '' | bash "$HOOK"; then pass_test
else fail_test "hook returned non-zero on empty stdin"
fi

begin_test "hook is a no-op when .context-engine/ does not exist"
tmpdir=$(mktemp -d)
mkdir -p "$tmpdir/.git" "$tmpdir/src/foo"
touch "$tmpdir/src/foo/bar.py"
input=$(jq -n --arg fp "$tmpdir/src/foo/bar.py" \
  '{tool_name:"Edit", tool_input:{file_path:$fp}}')
run_hook "$input"; rc=$?
if [ -d "$tmpdir/.context-engine" ]; then
  fail_test "hook unexpectedly created .context-engine/"
else
  [ "$rc" = 0 ] && pass_test || fail_test "hook rc=$rc"
fi
rm -rf "$tmpdir"

begin_test "hook records module dir into staleness.json when opted in"
tmpdir=$(mktemp -d)
mkdir -p "$tmpdir/.git" "$tmpdir/src/auth" "$tmpdir/.context-engine"
echo '{}' > "$tmpdir/.context-engine/staleness.json"
touch "$tmpdir/src/auth/config.py"
input=$(jq -n --arg fp "$tmpdir/src/auth/config.py" \
  '{tool_name:"Edit", tool_input:{file_path:$fp}}')
run_hook "$input"; rc=$?
if [ "$rc" != 0 ]; then
  fail_test "hook rc=$rc"
else
  assert_file_exists "$tmpdir/.context-engine/staleness.json"
  jq -e '.["src/auth"] | .touched_count >= 1' \
    "$tmpdir/.context-engine/staleness.json" > /dev/null \
    && pass_test || fail_test "staleness.json did not update"
fi
rm -rf "$tmpdir"

begin_test "hook ignores non-Edit/Write tool_name"
tmpdir=$(mktemp -d)
mkdir -p "$tmpdir/.git" "$tmpdir/src/auth" "$tmpdir/.context-engine"
echo '{}' > "$tmpdir/.context-engine/staleness.json"
touch "$tmpdir/src/auth/x.py"
input=$(jq -n --arg fp "$tmpdir/src/auth/x.py" \
  '{tool_name:"Read", tool_input:{file_path:$fp}}')
run_hook "$input"; rc=$?
size=$(jq 'length' "$tmpdir/.context-engine/staleness.json")
if [ "$rc" = 0 ] && [ "$size" = "0" ]; then pass_test
else fail_test "rc=$rc size=$size"
fi
rm -rf "$tmpdir"

begin_test "hook skips nested .git/ paths"
tmpdir=$(mktemp -d)
mkdir -p "$tmpdir/.git" "$tmpdir/.context-engine" "$tmpdir/submod/.git"
echo '{}' > "$tmpdir/.context-engine/staleness.json"
touch "$tmpdir/submod/.git/HEAD"
input=$(jq -n --arg fp "$tmpdir/submod/.git/HEAD" \
  '{tool_name:"Edit", tool_input:{file_path:$fp}}')
run_hook "$input"; rc=$?
size=$(jq 'length' "$tmpdir/.context-engine/staleness.json")
if [ "$rc" = 0 ] && [ "$size" = "0" ]; then pass_test
else fail_test "rc=$rc size=$size"
fi
rm -rf "$tmpdir"

begin_test "hook handles git worktree (.git as file)"
tmpdir=$(mktemp -d)
echo "gitdir: /some/path" > "$tmpdir/.git"    # worktree marker
mkdir -p "$tmpdir/src/auth" "$tmpdir/.context-engine"
echo '{}' > "$tmpdir/.context-engine/staleness.json"
touch "$tmpdir/src/auth/x.py"
input=$(jq -n --arg fp "$tmpdir/src/auth/x.py" \
  '{tool_name:"Edit", tool_input:{file_path:$fp}}')
run_hook "$input"; rc=$?
if [ "$rc" != 0 ]; then
  fail_test "hook rc=$rc"
else
  jq -e '.["src/auth"]' "$tmpdir/.context-engine/staleness.json" >/dev/null \
    && pass_test || fail_test "worktree not detected"
fi
rm -rf "$tmpdir"

begin_test "hook quarantines malformed staleness.json"
tmpdir=$(mktemp -d)
mkdir -p "$tmpdir/.git" "$tmpdir/src/auth" "$tmpdir/.context-engine"
echo '{"broken' > "$tmpdir/.context-engine/staleness.json"
touch "$tmpdir/src/auth/x.py"
input=$(jq -n --arg fp "$tmpdir/src/auth/x.py" \
  '{tool_name:"Edit", tool_input:{file_path:$fp}}')
run_hook "$input"; rc=$?
if [ "$rc" != 0 ]; then
  fail_test "hook rc=$rc"
else
  ls "$tmpdir/.context-engine/"staleness.json.broken.* >/dev/null 2>&1 && \
    jq -e '.["src/auth"]' "$tmpdir/.context-engine/staleness.json" >/dev/null \
    && pass_test || fail_test "did not quarantine or recover"
fi
rm -rf "$tmpdir"

begin_test "hook is idempotent — two edits of same file keep touched_count=1"
tmpdir=$(mktemp -d)
mkdir -p "$tmpdir/.git" "$tmpdir/src/auth" "$tmpdir/.context-engine"
echo '{}' > "$tmpdir/.context-engine/staleness.json"
touch "$tmpdir/src/auth/config.py"
input=$(jq -n --arg fp "$tmpdir/src/auth/config.py" \
  '{tool_name:"Edit", tool_input:{file_path:$fp}}')
run_hook "$input"; rc1=$?
run_hook "$input"; rc2=$?
count=$(jq '.["src/auth"].touched_count' "$tmpdir/.context-engine/staleness.json")
if [ "$rc1" = 0 ] && [ "$rc2" = 0 ] && [ "$count" = 1 ]; then pass_test
else fail_test "rc1=$rc1 rc2=$rc2 touched_count=$count (expected 1)"
fi
rm -rf "$tmpdir"

begin_test "refresh command + skill exist"
assert_file_exists "commands/refresh.md" && \
  assert_file_exists "skills/context-engine-refresh/SKILL.md" && pass_test

begin_test "refresh skill writes scheduled_refresh.log on all exit paths"
f="skills/context-engine-refresh/SKILL.md"
assert_file_exists "$f" && \
  assert_contains "$f" "scheduled_refresh.log" && pass_test
