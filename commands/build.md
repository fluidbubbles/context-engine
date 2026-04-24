---
description: Full-auto context-engine pipeline. Generate compass files for every module.
argument-hint: "[target_repo] [--resume <ts>]"
allowed-tools: Read, Write, Bash, Agent, Glob, Grep, Edit
---

<!--
Usage:
  /context:build
  /context:build /path/to/repo
  /context:build --resume 20260419T140000Z
-->

Parse `$ARGUMENTS`:

- First non-`--` token: `target_repo` (default `.`).
- `--resume <ts>`: continue a prior run.

Invoke the `context-engine-build` skill from this plugin. The skill
handles phases 0-4, config injection into Agent dispatches,
`.phaseN.done`/`.phase3_round<N>.done` markers, per-phase retries,
rate-limit adaptation, backups, and the final merge via
`scripts/merge.sh`.
