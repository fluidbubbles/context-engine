---
description: "Re-run one phase for debugging. Modes: explore, analyze, review."
argument-hint: "<phase> [module_path] [--resume <ts>]"
allowed-tools: Read, Write, Bash, Agent, Glob, Grep, Edit
---

<!--
Usage:
  /context:debug explore                # phase 0
  /context:debug analyze                # phase 1 all modules
  /context:debug analyze src/auth       # phase 1 one module
  /context:debug review src/auth        # phase 3 for one module
-->

Parse `$ARGUMENTS` into `phase` (required), `target` (optional, second positional), and `--resume <ts>` (optional flag — only meaningful for `explore`).

- **explore**: Run Phase 0. Create a fresh run dir
  (`<repo>/.context-engine/runs/<ts>/`) or reuse `--resume <ts>` if
  given. Load config (merge `<repo>/.context-engine/config.json` over
  `${CLAUDE_PLUGIN_ROOT}/config.default.json`). Use the Agent tool to
  invoke `explorer` with target_repo/run_dir/config Invocation context.
  Report module count + ignored-dir count.
- **analyze**: Find latest run dir; load `module_list.json`; filter to
  `target` if given; use Agent in waves of `config.max_parallel` to
  invoke `analyst` per module. Touch `.phase1.done` when complete.
- **review**: Find latest run dir; require `target`; delete old
  `critiques/<slug>-round*.json` and `fixes/<slug>.json`; run the
  3-round critic+fixer loop for that one module. Do NOT re-merge.

If `phase` not in {`explore`,`analyze`,`review`}, print usage and exit.
