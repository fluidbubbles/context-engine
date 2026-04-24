#!/usr/bin/env bash
set -u
PLUGIN_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export PLUGIN_ROOT
cd "$PLUGIN_ROOT"

source tests/lib/assert.sh

printf 'context-engine plugin tests\n===========================\n'

failed_files=()
shopt -s nullglob
for tf in tests/t/*.sh; do
  printf '\n[ %s ]\n' "$(basename "$tf")"
  before_fail=$FAIL
  # shellcheck disable=SC1090
  source "$tf"
  if [ "$FAIL" -gt "$before_fail" ]; then
    failed_files+=("$tf")
  fi
done
shopt -u nullglob

echo
report
if [ ${#failed_files[@]} -gt 0 ]; then
  printf 'Files with failures:\n'
  printf '  %s\n' "${failed_files[@]}"
  exit 1
fi
