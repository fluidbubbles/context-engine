# context-engine — Installation Guide

## Requirements

- **bash 4+**
- **jq** — `brew install jq` / `apt install jq`
- **flock** — `brew install util-linux` (macOS); built-in on Linux
- **Claude Code CLI** — `claude` on `PATH`

Verify:

```bash
jq --version && flock --version 2>/dev/null; claude --version
```

## Recommended: one-line install (marketplace)

```bash
claude plugin marketplace add fluidbubbles/context-engine
claude plugin install context-engine@context-engine
```

This registers the marketplace, installs the plugin user-globally, wires up
the slash commands, and registers the `PostToolUse` staleness hook. No manual
`settings.json` editing.

Update later:

```bash
claude plugin update context-engine@context-engine
```

Uninstall:

```bash
claude plugin uninstall context-engine@context-engine
claude plugin marketplace remove context-engine
```

## Manual install (no marketplace)

Use this if you want to vendor the plugin into a repo or run a local fork.

### Per-repo

```bash
git clone https://github.com/fluidbubbles/context-engine.git .claude/plugins/context-engine
```

Then enable the plugin in `.claude/settings.json`:

```json
{ "enabledPlugins": { "context-engine": true } }
```

### User-global

```bash
git clone https://github.com/fluidbubbles/context-engine.git ~/.claude/plugins/context-engine
```

Enable in `~/.claude/settings.json`:

```json
{ "enabledPlugins": { "context-engine": true } }
```

Commands (`commands/`), agents (`agents/`), skills (`skills/`), and the
`PostToolUse` hook (`hooks/post-edit-mark-stale.sh`) are all declared inside
the plugin manifest and auto-register once the plugin is enabled. `${CLAUDE_PLUGIN_ROOT}`
resolves at load time, so no absolute paths need editing.

## Scheduled refresh via /schedule

```
/schedule every 30 minutes: /context:refresh .
```

`/schedule list` to view, `/schedule cancel <id>` to remove. Use
`/context:build .` only for the initial bootstrap or a full manual rebuild.

## First run

```
/context:build .
```

Runs five phases (explore → analyze → write → critique/fix → merge), writing
intermediate artefacts under `.context-engine/runs/<timestamp>/` and merged
compass blocks into each module's `CLAUDE.md`. A `.phase4.done` sentinel
marks completion.

Check results:

```bash
ls .context-engine/runs/
cat .context-engine/runs/<latest>/report.md
find . -name CLAUDE.md -not -path '*/.git/*'
```

## Verifying the install

```bash
bash tests/test_plugin.sh   # pure bash, no Claude API calls
```

Should report `N passed, 0 failed`.
