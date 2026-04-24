---
description: Incremental refresh — re-analyze only modules touched since last build.
argument-hint: "[target_repo]"
allowed-tools: Read, Write, Bash, Agent, Edit, Glob, Grep
---

<!--
Usage:
  /context:refresh
  /context:refresh /path/to/repo
-->

Use the `context-engine-refresh` skill to incrementally refresh compass
files for modules marked stale in
`<target_repo>/.context-engine/staleness.json`. Always appends a line
to `scheduled_refresh.log` on exit so cron-fired invocations have a
failure-reporting path.
