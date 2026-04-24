# Contributing to context-engine

Thanks for your interest. This is a small plugin and contributions are welcome.

## Development setup

```bash
git clone https://github.com/fluidbubbles/context-engine.git
cd context-engine
bash tests/test_plugin.sh   # pure bash, no Claude API calls — should be 99 passed
```

You need `bash 4+`, `jq`, and `flock` (on Linux; macOS tolerates missing flock).

## Running the plugin against a repo during development

```bash
# Point Claude Code at the local checkout
ln -s "$(pwd)" ~/.claude/plugins/context-engine
# Enable in ~/.claude/settings.json:
#   { "enabledPlugins": { "context-engine": true } }
```

Then open any repo in Claude Code and run `/context:build .`.

## Before submitting a PR

- `bash tests/test_plugin.sh` must pass (CI enforces this).
- If you added a new agent prompt, add a test that asserts its frontmatter parses
  and declares required tools.
- If you touched `scripts/merge.sh`, add or update a fixture under
  `tests/fixtures/merge-scenarios/`.
- Keep `.claude-plugin/plugin.json`'s version synced with the CHANGELOG entry.

## Scope of changes we accept

- Bug fixes for the merge script, hook, or validator.
- New agent prompts (e.g., a dedicated `tester` role) — provided they don't
  bloat the 3-round critic loop budget.
- Platform adapters (Codex, Cursor, etc.) — see the "multi-platform" section
  of the roadmap in the issue tracker.

## Scope of changes we will likely decline

- Changes that break the byte-verbatim preservation invariant outside the
  marker-delimited compass block.
- New runtime dependencies beyond `bash`, `jq`, `flock`.
- LLM-based merge or validation (the point of the bash merge is that it is
  deterministic).

## License

By submitting a PR you agree your contribution is licensed under MIT.
