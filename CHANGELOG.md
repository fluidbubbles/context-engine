# Changelog

All notable changes to context-engine are documented here. Format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/); versions follow
[Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [0.1.0] — 2026-04-24

Initial public release.

### Added
- 5-stage pipeline: explore → analyze → write → 3-round critique loop → merge.
- Subagents: `explorer`, `analyst`, `writer`, `critic`, `fixer`.
- Slash commands: `/context:build`, `/context:refresh`, `/context:validate`,
  `/context:debug`.
- `PostToolUse` staleness hook (`hooks/post-edit-mark-stale.sh`) that marks
  edited modules stale via `jq` + `flock`.
- Deterministic bash merge script (`scripts/merge.sh`) — byte-verbatim
  preservation of human prose outside the marker-delimited compass block.
- Plugin unit tests under `tests/` (`bash tests/test_plugin.sh`, no LLM calls).
- Install guide for per-repo and user-global deployment (`INSTALL.md`).

[0.1.0]: https://github.com/fluidbubbles/context-engine/releases/tag/v0.1.0
