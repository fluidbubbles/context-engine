---
description: Deterministic FS check. No LLM.
argument-hint: "[target_repo]"
allowed-tools: Bash, Read
---

<!--
Usage:
  /context:validate
  /context:validate /path/to/repo
-->

Run `${CLAUDE_PLUGIN_ROOT}/scripts/validate.sh <target>` where target is
`$ARGUMENTS` or `.` by default. Print the script output; then Read
`<target>/.context-engine/validate.json` and summarize violations.

Exit 0 passed, 1 violations, 2 nothing to validate, 3 usage error.
