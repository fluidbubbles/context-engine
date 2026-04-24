#!/usr/bin/env bash
# context-engine validate — deterministic FS checks. No LLM.
#
# Usage: validate.sh <target_repo>
# Exits:
#   0 — passed
#   1 — violations found
#   2 — nothing to validate (use /context:build first)
#   3 — usage error
set -uo pipefail

target="${1:-.}"
[ -d "$target" ] || { echo "ERROR: not a directory: $target" >&2; exit 3; }
target=$(cd "$target" && pwd)

begin_re='^<!-- context-engine:begin'
end_re='^<!-- context-engine:end -->'

# Empty-repo guard
has_run=0; has_claude=0
[ -d "$target/.context-engine" ] && has_run=1
if find "$target" -name CLAUDE.md -not -path "*/.git/*" \
    -not -path "*/node_modules/*" -not -path "*/.venv/*" -print -quit | grep -q .; then
  has_claude=1
fi
if [ $has_run -eq 0 ] && [ $has_claude -eq 0 ]; then
  echo "ERROR: no .context-engine/ and no CLAUDE.md in $target" >&2
  echo "Run /context:build first." >&2
  exit 2
fi

violations=()
report="$target/.context-engine/validate.json"
mkdir -p "$(dirname "$report")"

while IFS= read -r -d '' claude_md; do
  module_dir=$(dirname "$claude_md")

  # grep -c: rc=0 if found, rc=1 if zero matches, rc>=2 on real errors.
  # Explicit rc check — do not use `|| true` (would swallow real errors).
  set +e
  begin_count=$(grep -c -E "$begin_re" "$claude_md"); rc_b=$?
  end_count=$(grep -c -E "$end_re" "$claude_md");     rc_e=$?
  set -e
  if [ "$rc_b" -ne 0 ] && [ "$rc_b" -ne 1 ]; then
    violations+=("$claude_md: grep error counting begin markers (rc=$rc_b)")
    continue
  fi
  if [ "$rc_e" -ne 0 ] && [ "$rc_e" -ne 1 ]; then
    violations+=("$claude_md: grep error counting end markers (rc=$rc_e)")
    continue
  fi

  if [ "$begin_count" -gt 1 ] || [ "$end_count" -gt 1 ]; then
    violations+=("$claude_md: duplicate block markers (begin=$begin_count end=$end_count)")
    continue
  fi
  if [ "$begin_count" != "$end_count" ]; then
    violations+=("$claude_md: unclosed block (begin=$begin_count end=$end_count)")
    continue
  fi
  [ "$begin_count" -eq 0 ] && continue   # file has no generated block

  # Line count — count directly, avoid command-substitution newline-strip
  if ! block_lines=$(awk -v b="$begin_re" -v e="$end_re" '
    $0 ~ b {in_b=1}
    in_b {n++}
    $0 ~ e {in_b=0}
    END {print n+0}
  ' "$claude_md"); then
    violations+=("$claude_md: awk line-count failed")
    continue
  fi
  if [ -z "$block_lines" ] || ! [ "$block_lines" -eq "$block_lines" ] 2>/dev/null; then
    violations+=("$claude_md: non-numeric block line count: '$block_lines'")
    continue
  fi

  if [ "$block_lines" -lt 25 ] || [ "$block_lines" -gt 35 ]; then
    violations+=("$claude_md: block too long or too short ($block_lines lines; expected 25..35)")
  fi

  # Extract backtick-quoted tokens. Split into two stages so each can
  # be rc-checked correctly: awk (block extraction) MUST succeed — any
  # nonzero rc is a real error. grep|tr|sort allows grep rc=1 (no
  # matches is legitimate; many blocks have no path references).
  extracted=$(mktemp)
  raw=$(mktemp)
  if ! awk -v b="$begin_re" -v e="$end_re" '
    $0 ~ b {in_b=1}
    in_b {print}
    $0 ~ e {in_b=0}
  ' "$claude_md" > "$raw"; then
    violations+=("$claude_md: awk block-extraction failed")
    rm -f "$raw" "$extracted"
    continue
  fi
  # PIPESTATUS captures each stage; grep rc=1 ok, rc>=2 is a real error.
  # Copy the whole array in one assignment — any subsequent simple command
  # resets PIPESTATUS, so `gr_rc=${PIPESTATUS[0]}; tr_rc=${PIPESTATUS[1]}`
  # would read PIPESTATUS from the previous assignment, not the pipeline.
  set +e
  grep -oE '`[^` ]+`' "$raw" | tr -d '`' | sort -u > "$extracted"
  pipestatus=("${PIPESTATUS[@]}")
  set -e
  gr_rc=${pipestatus[0]}
  tr_rc=${pipestatus[1]}
  sort_rc=${pipestatus[2]}
  rm -f "$raw"
  if [ "$gr_rc" -ne 0 ] && [ "$gr_rc" -ne 1 ]; then
    violations+=("$claude_md: grep error in path extraction (rc=$gr_rc)")
    rm -f "$extracted"
    continue
  fi
  if [ "$tr_rc" -ne 0 ] || [ "$sort_rc" -ne 0 ]; then
    violations+=("$claude_md: I/O failure in path extraction (check \$TMPDIR capacity; tr=$tr_rc sort=$sort_rc)")
    rm -f "$extracted"
    continue
  fi

  while IFS= read -r p; do
    [ -z "$p" ] && continue
    # Skip obvious non-paths (bare words without separators or extensions)
    case "$p" in
      */*) ;;          # has slash → treat as path
      *.*) ;;          # has dot → treat as file with ext
      *) continue ;;   # bare word, likely not a path reference
    esac
    if [ -e "$module_dir/$p" ] || [ -e "$target/$p" ]; then
      continue
    fi
    violations+=("$claude_md: broken path reference: $p")
  done < "$extracted"
  rm -f "$extracted"
done < <(find "$target" -name CLAUDE.md -not -path "*/.git/*" \
          -not -path "*/node_modules/*" -not -path "*/.venv/*" -print0)

# Emit report using jq for safe JSON escape
tmp=$(mktemp)
passed=true
[ "${#violations[@]}" -ne 0 ] && passed=false

# Build violations array via jq for proper escaping
violations_json="[]"
if [ "${#violations[@]}" -gt 0 ]; then
  if ! violations_json=$(printf '%s\n' "${violations[@]}" | jq -R . | jq -s .); then
    echo "ERROR: jq failed to encode violations array" >&2
    exit 3
  fi
fi

if ! jq -n --arg ts "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
      --arg tgt "$target" \
      --argjson viols "$violations_json" \
      --argjson n "${#violations[@]}" \
      --argjson ok "$passed" '
{
  validated_at: $ts,
  target: $tgt,
  violations: $viols,
  violation_count: $n,
  passed: $ok
}' > "$tmp"; then
  echo "ERROR: jq failed to build report JSON" >&2
  rm -f "$tmp"
  exit 3
fi
mv "$tmp" "$report" || { echo "ERROR: mv report failed" >&2; exit 3; }

if [ "${#violations[@]}" -ne 0 ]; then
  echo "VALIDATE FAILED (${#violations[@]} violations):" >&2
  printf '  %s\n' "${violations[@]}" >&2
  echo "Report: $report" >&2
  exit 1
fi

echo "VALIDATE PASSED — $report"
exit 0
