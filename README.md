# context-engine

[![tests](https://github.com/fluidbubbles/context-engine/actions/workflows/tests.yml/badge.svg)](https://github.com/fluidbubbles/context-engine/actions/workflows/tests.yml)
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

Manual install (git clone / per-repo / hook wiring without the marketplace),
uninstall, and troubleshooting are in [`INSTALL.md`](./INSTALL.md).

## Why

Large repos starve Claude of context. Grepping is slow, root `CLAUDE.md` is
too coarse, manual per-module docs rot. context-engine spawns a subagent
swarm that reads every module once, drafts a compass, critiques it three times,
and merges the result into nested `CLAUDE.md` files. An edit-aware hook keeps
them fresh.

## Example output

What a generated compass block looks like (from a real Python project):

```markdown
<!-- context-engine:begin -->
# . — compass

## What this module does
Project-level configuration layer for RecruiterVoiceBot: defines the build
system, dependency pins, ruff linting rules, and the authoritative design
docs (`architecture.md`, `system-specs.md`) that all runtime code implements.

## Quick commands
```bash
source .venv/bin/activate
uv pip install -e ".[dev]"
ruff check .
python -m pytest tests/
```

## Key files
- `pyproject.toml` — build system, pinned deps, ruff target (py312)
- `architecture.md` — canonical Scriptwriter/Director/Analyzer scene design
- `CLAUDE.md` — enforced Python 3.13 + coding conventions for AI assistants

## Non-obvious patterns
- `CLAUDE.md` mandates Python 3.13 but `pyproject.toml` sets
  `requires-python = ">=3.12"` — a 3.12 venv satisfies the build but violates
  CLAUDE.md.
- `dashscope>=1.23.9` is a non-optional runtime dep, so the Qwen3-Omni backend
  is always installed even for OpenAI-only deployments.

## Cross-module deps
- Consumed by: `src/recruiter_agent`
- Consumed by: `.claude/plugins/recruiter-harness`
<!-- context-engine:end -->
```

The interesting signal is in "Non-obvious patterns" and "Cross-module deps" —
facts that grep alone wouldn't surface.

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

## Cost and runtime

Each module dispatches: **1 analyst + 1 writer + up to 3 critics + up to 3 fixers**
≈ 6–9 Sonnet calls per module (fewer when early critic rounds pass).

| Repo size | LLM calls (typical) | Wall clock | Rough cost (Sonnet) |
|---|---|---|---|
| 10 modules | ~70 | 1–2 min | $0.20–$0.50 |
| 100 modules | ~700 | 5–10 min | $2–$5 |
| 500 modules | ~3,500 | 25–45 min | $10–$25 |

Wall clock assumes `max_parallel=8`. Bump it higher on paid tiers; lower on
rate-limited accounts. `/context:refresh` only hits touched modules, so
steady-state cost after the first build is a fraction of the above.

## Requirements

- `bash 4+`
- `jq` — `brew install jq` or `apt install jq`
- `flock` — `brew install util-linux` on macOS; built-in on Linux
- `claude` CLI on `PATH`

## Configuration

Override any default by dropping a `.context-engine/config.json` into the
target repo. Only the keys you set are overridden:

```json
{
  "max_parallel": 16,
  "min_files_per_module": 5,
  "critic_rounds": 2,
  "min_score": 4.0,
  "ignore_globs": ["node_modules/**", "dist/**", "my-generated-code/**"]
}
```

Defaults are in [`config.default.json`](./config.default.json).

## Keeping it fresh

The staleness hook marks modules as dirty on every edit. Two ways to refresh:

- **Manual**: run `/context:refresh .` whenever.
- **Scheduled**: if you have the
  [superpowers](https://github.com/anthropics/claude-code-plugins) plugin's
  `/schedule` skill, run `/schedule every 30 minutes: /context:refresh .`
  Otherwise wire a cron entry that calls `claude -p "/context:refresh /path/to/repo"`
  on the cadence you want.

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

CI runs this on every push on macOS and Ubuntu.

## License

MIT — see [LICENSE](./LICENSE).
