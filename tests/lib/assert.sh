#!/usr/bin/env bash
# Test helpers. Each assert returns 0/1 on pass/fail. Never call exit.
set -u

PASS=0
FAIL=0
CURRENT_TEST=""
# RESOLVED tracks whether the currently-open begin_test block has
# reached a pass_test or fail_test terminator. If the test chain
# short-circuits on a raw bash conditional (e.g., `! grep -q`) that
# bypasses the assert_* helpers, neither terminator fires and the
# test silently evaporates — framework counters don't increment
# and the "N passed, M failed" summary is off by one with no
# indication. R10 found one such case (08_build_skill.sh:104-109,
# where a negative grep matched prose examples of the bad pattern).
# Set to "yes" initially so the very first begin_test doesn't
# false-positive; flipped to "no" on begin_test entry and back to
# "yes" by pass_test / fail_test.
RESOLVED=yes

_check_prev_resolved() {
  if [ "$RESOLVED" = "no" ]; then
    FAIL=$((FAIL+1))
    printf 'FAIL (unresolved — chain short-circuited before pass_test/fail_test)\n' >&2
    printf '    last test: %s\n' "$CURRENT_TEST" >&2
  fi
}

begin_test() {
  _check_prev_resolved
  CURRENT_TEST="$1"
  RESOLVED=no
  printf '  -- %s ... ' "$1"
}
pass_test() { RESOLVED=yes; PASS=$((PASS+1)); printf 'PASS\n'; }
fail_test() { RESOLVED=yes; FAIL=$((FAIL+1)); printf 'FAIL\n  %s\n' "$1" >&2; }

assert_file_exists() {
  [ -f "$1" ] || { fail_test "missing file: $1"; return 1; }
}
assert_executable() {
  [ -x "$1" ] || { fail_test "not executable: $1"; return 1; }
}
assert_json_parses() {
  jq empty "$1" 2>/dev/null || { fail_test "invalid JSON: $1"; return 1; }
}
assert_equal() {
  [ "$1" = "$2" ] || { fail_test "expected [$2], got [$1]"; return 1; }
}
assert_byte_equal() {
  cmp -s "$1" "$2" || { fail_test "byte diff: $1 vs $2"; return 1; }
}
assert_contains() {
  grep -qF -- "$2" "$1" || { fail_test "$1 missing: $2"; return 1; }
}
# Negative substring assertion. Unlike bare `! grep -q`, this calls
# fail_test on a match so the test cannot silently evaporate when
# the assertion fires mid-chain. Prefer this over bare `! grep ...`
# in begin_test / pass_test chains.
assert_not_contains() {
  if grep -qF -- "$2" "$1"; then
    fail_test "$1 should not contain: $2"
    return 1
  fi
  return 0
}
# Negative regex assertion — same safety property, for cases where
# the forbidden pattern is a regex (e.g., "bare `if ! {` at line
# start with nothing after").
assert_not_matches_regex() {
  if grep -qE -- "$2" "$1"; then
    fail_test "$1 should not match regex: $2"
    return 1
  fi
  return 0
}
report() {
  _check_prev_resolved
  printf '\n%d passed, %d failed\n' "$PASS" "$FAIL"
  [ "$FAIL" -eq 0 ]
}
