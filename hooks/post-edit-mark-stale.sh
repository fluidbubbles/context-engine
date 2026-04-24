#!/usr/bin/env bash
# context-engine staleness hook (PostToolUse).
# Reads event JSON from stdin. Fields used:
#   .tool_name              (string)
#   .tool_input.file_path   (string — for Edit/Write/NotebookEdit)
#
# Invariants:
# - Never creates <repo>/.context-engine/ — user must opt in via
#   /context:build
# - Fails open: any error must not break the editor
# - Tolerates missing jq, malformed staleness.json, git worktrees,
#   nested .git directories, concurrent invocations (flock)
set -u

# Forensic breadcrumb. Only logs post-repo-discovery errors (we can't
# identify a repo before parsing stdin). Fails silently if the log can't
# be written — the hook itself must never block the editor.
hook_log() {
  [ -d "${repo_root:-}/.context-engine" ] || return 0
  local ts
  ts=$(date -u +%Y-%m-%dT%H:%M:%SZ 2>/dev/null || echo unknown)
  printf '%s|%s\n' "$ts" "$1" \
    >> "$repo_root/.context-engine/hook-errors.log" 2>/dev/null || :
}

# Read stdin. If empty or not JSON, exit 0.
payload=""
if [ ! -t 0 ]; then
  payload=$(cat)
fi
[ -n "$payload" ] || exit 0

# Need jq to parse stdin JSON. Without it, fail open (exit 0) — the only
# alternative would be regex-scraping the payload, which is fragile. No
# forensic log here: we have not yet discovered which repo to log into.
if ! command -v jq >/dev/null 2>&1; then
  exit 0
fi

# Parse event
tool_name=$(printf '%s' "$payload" | jq -r '.tool_name // ""' 2>/dev/null) || exit 0
case "$tool_name" in
  Edit|Write|NotebookEdit) ;;
  *) exit 0 ;;
esac

# Edit/Write use .tool_input.file_path; NotebookEdit uses .tool_input.notebook_path.
file_path=$(printf '%s' "$payload" \
  | jq -r '.tool_input.file_path // .tool_input.notebook_path // ""' 2>/dev/null) || exit 0
[ -n "$file_path" ] || exit 0

# Canonicalize (best-effort; absolute path required)
case "$file_path" in
  /*) ;;
  *)
    if [ -e "$file_path" ]; then
      file_path=$(cd "$(dirname "$file_path")" 2>/dev/null && pwd)/$(basename "$file_path")
    else
      exit 0
    fi
    ;;
esac
[ -e "$file_path" ] || exit 0

# Walk ancestors for .context-engine/. If none found, user hasn't opted in.
dir=$(dirname "$file_path")
repo_root=""
while [ "$dir" != "/" ] && [ -n "$dir" ]; do
  if [ -d "$dir/.context-engine" ]; then
    repo_root="$dir"
    break
  fi
  dir=$(dirname "$dir")
done
[ -n "$repo_root" ] || exit 0

rel_file="${file_path#$repo_root/}"
module=$(dirname "$rel_file")
[ "$module" = "." ] && exit 0

# Ignore module paths that are themselves special — including nested
# .git, .venv, node_modules etc.
case "$module" in
  .git|.git/*|*/.git|*/.git/*) exit 0 ;;
  .venv|.venv/*|*/.venv|*/.venv/*) exit 0 ;;
  node_modules|node_modules/*|*/node_modules|*/node_modules/*) exit 0 ;;
  dist|dist/*|build|build/*) exit 0 ;;
  .context-engine|.context-engine/*) exit 0 ;;
esac

staleness="$repo_root/.context-engine/staleness.json"
lock="$repo_root/.context-engine/staleness.lock"

# Acquire lock (best-effort; if flock unavailable, skip without blocking)
if command -v flock >/dev/null 2>&1; then
  exec 9>"$lock"
  flock -w 5 9 || exit 0
fi

# Initialize if missing
[ -f "$staleness" ] || echo '{}' > "$staleness"

# Quarantine if malformed. If the quarantine mv fails we refuse to
# clobber — losing the malformed content silently would destroy
# forensic evidence.
if ! jq empty "$staleness" >/dev/null 2>&1; then
  ts=$(date -u +%Y%m%dT%H%M%SZ)
  if ! mv "$staleness" "$staleness.broken.$ts" 2>/dev/null; then
    hook_log "quarantine_mv_failed|target=$staleness|would_lose_malformed"
    exit 0
  fi
  echo '{}' > "$staleness" || { hook_log "quarantine_reinit_failed"; exit 0; }
fi

# Append module; ensure touched_count is count of unique entries.
# Positional mktemp template is portable (BSD+GNU); `-p DIR` is GNU-only.
now=$(date -u +%Y-%m-%dT%H:%M:%SZ)
tmp=$(mktemp "$repo_root/.context-engine/.staleness.XXXXXX") \
  || { hook_log "mktemp_failed|module=$module|file=$rel_file"; exit 0; }
if jq --arg m "$module" --arg f "$rel_file" --arg now "$now" '
  .[$m] = (.[$m] // {"touched_since": [], "touched_count": 0, "last_refresh": null})
  | .[$m].touched_since = ((.[$m].touched_since // []) + [$f] | unique)
  | .[$m].touched_count = (.[$m].touched_since | length)
  | .[$m].last_seen = $now
' "$staleness" > "$tmp" 2>/dev/null; then
  if ! mv "$tmp" "$staleness"; then
    hook_log "staleness_mv_failed|module=$module|file=$rel_file"
    rm -f "$tmp"
  fi
else
  hook_log "jq_update_failed|module=$module|file=$rel_file"
  rm -f "$tmp"
fi
exit 0
