#!/usr/bin/env bash
# context-engine merge — deterministic, byte-verbatim preservation.
#
# Usage: merge.sh <target_claude_md> <draft_block_file> <run_dir>
# Cases:
#   A. target doesn't exist       -> create with just the draft (atomic mv)
#   B. target has exactly 1 pair  -> replace content between markers (atomic mv)
#   C. target has 0 markers       -> append, one blank line separator (atomic mv)
#   D. malformed (count mismatch
#      or duplicate markers)      -> REFUSE (exit 2), do not modify
#
# VERBATIM invariant: byte-identical prefix/suffix before and after.
# Markers are matched at line start only (no embedded-in-prose matches).
#
# Failure discipline: every mutating op is guarded by an rc check — either
# individually (mkdir/cp/mv/awk/cat), or as a group-redirect for the refusal
# block where several `printf`s share one `>> file` target. ENOSPC / EACCES /
# OOM all cause exit 3, leaving target unchanged (the tmpfile is cleaned by
# the EXIT trap). Grep rc is explicitly captured because rc=1 is valid
# ("not found").

set -uo pipefail

die() { echo "merge: $1" >&2; exit "${2:-3}"; }
usage() { echo "usage: merge.sh <target> <draft> <run_dir>" >&2; exit 3; }

target="${1:-}"
draft="${2:-}"
run_dir="${3:-}"
[ -n "$target" ]  || usage
[ -n "$draft" ]   || usage
[ -n "$run_dir" ] || usage
[ -f "$draft" ] || die "draft not found: $draft"

begin_re='^<!-- context-engine:begin'
end_re='^<!-- context-engine:end -->'

# Cleanup temp files on any exit. Set after the _TMP_ variables are declared
# (via `:=`) so an early die() before mktemp still has safe unset expansion.
_TMP_MAIN=""
_TMP_PREFIX=""
_TMP_SUFFIX=""
cleanup() { rm -f "${_TMP_MAIN:-}" "${_TMP_PREFIX:-}" "${_TMP_SUFFIX:-}"; }
trap cleanup EXIT

# Portable mktemp: positional template (DIR/.name.XXXXXX) works on both
# BSD mktemp (macOS) and GNU mktemp. `-p DIR` semantics diverge across
# platforms — on GNU it sets the target directory; on BSD it's a fallback
# `tmpdir` for `-t prefix` mode. The positional template side-steps the
# ambiguity entirely and lands the tempfile next to the target for same-fs
# atomic mv.
mkstemp_in() {
  local dir="$1" prefix="$2"
  mktemp "$dir/.context_engine_${prefix}.XXXXXX"
}

# Case A: target does not exist — create atomically.
if [ ! -f "$target" ]; then
  target_dir=$(dirname "$target")
  mkdir -p "$target_dir" || die "mkdir failed: $target_dir"
  _TMP_MAIN=$(mkstemp_in "$target_dir" main) || die "mktemp failed in $target_dir"
  cp "$draft" "$_TMP_MAIN" || die "cp draft -> tmp failed"
  mv "$_TMP_MAIN" "$target" || die "mv tmp -> target failed"
  _TMP_MAIN=""
  echo "merge: case_a" >&2
  exit 0
fi

# Marker counts — anchored to line-start so human prose embedding the
# literal cannot be mistaken for a real marker.
set +e
begin_count=$(grep -c -E "$begin_re" "$target"); rc=$?
set -e
# grep exit: 0 = found, 1 = not found, >=2 = error
if [ $rc -ne 0 ] && [ $rc -ne 1 ]; then
  die "grep error on begin marker count (rc=$rc)" 2
fi
set +e
end_count=$(grep -c -E "$end_re" "$target"); rc=$?
set -e
if [ $rc -ne 0 ] && [ $rc -ne 1 ]; then
  die "grep error on end marker count (rc=$rc)" 2
fi

# Case D: malformed — duplicate markers (begin>1 or end>1) OR mismatch.
if [ "$begin_count" -gt 1 ] || [ "$end_count" -gt 1 ] \
   || [ "$begin_count" != "$end_count" ]; then
  mkdir -p "$run_dir" || die "mkdir failed: $run_dir"
  {
    printf '## merge refusal: %s\n' "$target"
    printf 'begin=%s end=%s\n' "$begin_count" "$end_count"
    printf 'refused_at: %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
    printf 'reason: existing CLAUDE.md has malformed marker pair\n\n'
  } >> "$run_dir/merge_refusals.md" || die "append to merge_refusals.md failed" 2
  echo "merge: REFUSED (case_d: begin=$begin_count end=$end_count)" >&2
  exit 2
fi

# Allocate temp files in the target's own directory — mv is atomic iff
# source and dest are on the same filesystem.
target_dir=$(dirname "$target")
_TMP_MAIN=$(mkstemp_in "$target_dir" main) || die "mktemp main failed"
_TMP_PREFIX=$(mkstemp_in "$target_dir" pfx) || die "mktemp prefix failed"
_TMP_SUFFIX=$(mkstemp_in "$target_dir" sfx) || die "mktemp suffix failed"

# Case B: replace between markers.
if [ "$begin_count" = 1 ] && [ "$end_count" = 1 ]; then
  awk -v b="$begin_re" 'BEGIN{p=1} p && $0 ~ b {p=0; next} p {print}' "$target" > "$_TMP_PREFIX" \
    || die "awk prefix extraction failed"
  awk -v e="$end_re" 'BEGIN{p=0} p {print} !p && $0 ~ e {p=1}' "$target" > "$_TMP_SUFFIX" \
    || die "awk suffix extraction failed"
  cat "$_TMP_PREFIX" "$draft" "$_TMP_SUFFIX" > "$_TMP_MAIN" \
    || die "concat prefix+draft+suffix failed"
  mv "$_TMP_MAIN" "$target" || die "mv tmp -> target failed (case_b)"
  _TMP_MAIN=""
  echo "merge: case_b" >&2
  exit 0
fi

# Case C: no markers -> append, one blank line separator.
# A "one blank line" gap means: ensure the file ends in \n, then append \n.
# Result: exactly one blank line between existing content and appended draft,
# regardless of whether the original had a trailing newline.
if [ "$begin_count" = 0 ] && [ "$end_count" = 0 ]; then
  cp "$target" "$_TMP_MAIN" || die "cp target -> tmp failed"
  # Check last byte (hex) — avoid command-substitution newline-strip trap.
  last_byte_hex=$(tail -c 1 "$_TMP_MAIN" | od -An -tx1 | tr -d ' \n') \
    || die "last-byte detection failed"
  # 0a = newline. If absent, append one.
  if [ "$last_byte_hex" != "0a" ]; then
    printf '\n' >> "$_TMP_MAIN" || die "append trailing newline failed"
  fi
  printf '\n' >> "$_TMP_MAIN" || die "append blank separator failed"
  cat "$draft" >> "$_TMP_MAIN" || die "append draft failed"
  mv "$_TMP_MAIN" "$target" || die "mv tmp -> target failed (case_c)"
  _TMP_MAIN=""
  echo "merge: case_c" >&2
  exit 0
fi

die "UNREACHABLE begin=$begin_count end=$end_count"
