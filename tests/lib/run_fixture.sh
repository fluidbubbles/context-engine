#!/usr/bin/env bash
set -euo pipefail
FIXTURE="$1"
[ -d "$FIXTURE" ] || { echo "fixture not found: $FIXTURE"; exit 2; }

if [ "${CONTEXT_ENGINE_E2E:-0}" != "1" ]; then
  echo "SKIP $FIXTURE (CONTEXT_ENGINE_E2E=0)"
  exit 0
fi

sandbox=$(mktemp -d)
cp -r "$FIXTURE/." "$sandbox/"
cd "$sandbox"

claude -p "/context:build ."

[ -d "$sandbox/.context-engine/runs" ] || { echo "no runs/"; exit 1; }
latest=$(ls -1dt "$sandbox/.context-engine/runs/"*/ | head -1)
[ -f "$latest/.phase4.done" ] || { echo "phase 4 not done"; exit 1; }

echo "E2E PASS: $FIXTURE -> $sandbox"
