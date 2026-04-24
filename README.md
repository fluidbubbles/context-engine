# context-engine

[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](./LICENSE)
[![Claude Code plugin](https://img.shields.io/badge/Claude%20Code-plugin-8A2BE2)](https://docs.claude.com/en/docs/claude-code/plugins)

A [Claude Code](https://docs.claude.com/en/docs/claude-code) plugin that
generates and self-maintains per-module compass files (nested `CLAUDE.md`) across
any repo. Each directory with ≥3 code files gets a concise (~30 line) compass
block inside a marker-delimited region. Human prose outside the markers is
preserved byte-for-byte.

Inspired by Meta's tribal-knowledge pre-compute engine.

## Install (one line)

```bash
claude plugin marketplace add fluidbubbles/context-engine && claude plugin install context-engine@context-engine
```

That's it. Commands (`/context:build`, `/context:refresh`, `/context:validate`,
`/context:debug`) become available and the edit-aware staleness hook auto-registers.

First run:

```
/context:build .
```

Manual install instructions (git clone / per-repo / hook wiring without the
marketplace) are in [`INSTALL.md`](./INSTALL.md).

## Why

Large repos starve Claude of context. Grepping is slow, `CLAUDE.md` at the root
is too coarse, and manual per-module docs rot. context-engine spawns a subagent
swarm that reads every module once, drafts a compass, critiques it three times,
and merges the result into nested `CLAUDE.md` files. An edit-aware hook keeps
them fresh.

## Commands

| Command | Purpose |
|---|---|
| `/context:build` | First run. Generate compass for every module. |
| `/context:refresh` | Re-analyze only modules touched since last run. |
| `/context:validate` | Deterministic filesystem check. No LLM calls. |
| `/context:debug <phase> [module]` | Re-run one phase. Phases: `explore`, `analyze`, `review`. |

## How it works

```
explore  →  analyze  →  write  →  critique ⟳ fix  (×3)  →  merge
 (1 run)   (N parallel) (N parallel)   (N parallel)     (bash, deterministic)
```

- Subagents run in parallel waves controlled by `max_parallel` (default 8).
- The merge step is a plain bash script, not an LLM — guarantees byte-verbatim
  preservation of human-authored prose.
- Incremental refresh is driven by `.context-engine/staleness.json`, populated
  by a `PostToolUse` hook that runs after every `Edit`/`Write`/`NotebookEdit`.
  The hook no-ops in repos that haven't run `/context:build` yet.

## Requirements

- `bash 4+`
- `jq` — `brew install jq` or `apt install jq`
- `flock` — `brew install util-linux` on macOS; built-in on Linux
- `claude` CLI on `PATH`

## Output

```bash
ls .context-engine/runs/               # per-run artefacts
cat .context-engine/runs/<latest>/report.md
find . -name CLAUDE.md -not -path '*/.git/*'
```

## Testing

```bash
bash tests/test_plugin.sh   # no Claude API calls, pure unit tests
```

## License

MIT — see [LICENSE](./LICENSE).
