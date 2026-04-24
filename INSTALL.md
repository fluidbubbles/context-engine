# context-engine — Installation Guide

## Requirements

Before installing, ensure the following are available on your system:

- **bash 4+** — required for associative arrays and modern shell features
- **jq** — JSON processing used by hooks and scripts (`brew install jq` / `apt install jq`)
- **flock** — file locking to prevent concurrent build races (`brew install util-linux` on macOS; built-in on Linux)
- **Claude Code CLI** — `claude` must be on your PATH

## Per-Repo Install

Install context-engine into a single repository:

```bash
PLUGIN_ROOT="/path/to/.claude/plugins/context-engine"

# 1. Copy the plugin into the repo's .claude directory
mkdir -p .claude/plugins
cp -r "$PLUGIN_ROOT" .claude/plugins/context-engine

# 2. Register commands (symlink or copy commands/ into .claude/commands/)
mkdir -p .claude/commands
cp .claude/plugins/context-engine/commands/*.md .claude/commands/

# 3. Enable the staleness hook (see "Enabling the Staleness Hook" below)
```

## User-Global Install

Install context-engine globally so it applies to every repo you open with Claude Code:

```bash
PLUGIN_ROOT="/path/to/.claude/plugins/context-engine"

# Copy plugin to user-global Claude config
mkdir -p ~/.claude/plugins
cp -r "$PLUGIN_ROOT" ~/.claude/plugins/context-engine

# Copy commands globally
mkdir -p ~/.claude/commands
cp ~/.claude/plugins/context-engine/commands/*.md ~/.claude/commands/
```

Then enable the staleness hook in `~/.claude/settings.json` (see below).

## Enabling the Staleness Hook

The staleness hook fires after every Edit/Write/NotebookEdit tool use. It reads
the tool event as JSON on **stdin**, extracts the edited file path, and marks the
containing module directory as stale in `.context-engine/staleness.json`.

The hook uses **flock** internally to serialise concurrent writes and **jq** to
parse stdin JSON.

Merge the following into your `~/.claude/settings.json` (or
`.claude/settings.json` for per-repo scope). Replace `<PLUGIN_ROOT>` with the
absolute path to the installed plugin directory.

```json
{
  "hooks": {
    "PostToolUse": [
      {
        "matcher": "Edit|Write|NotebookEdit",
        "hooks": [
          {
            "type": "command",
            "command": "bash \"<PLUGIN_ROOT>/hooks/post-edit-mark-stale.sh\""
          }
        ]
      }
    ]
  }
}
```

A pre-filled snippet is available at `hooks/settings-snippet.json` in the plugin
directory — copy and adapt it rather than typing from scratch.

## Scheduled Refresh via /schedule

To keep context fresh automatically, use the `/schedule` skill to set up a
recurring build:

```
/schedule every 30 minutes: /context:refresh .
```

This creates a cron-style trigger that runs the incremental refresh pipeline
on modules marked stale by the hook. View or cancel scheduled jobs with
`/schedule list` and `/schedule cancel <id>`. Use `/context:build .` only for
the initial bootstrap or a full manual rebuild.

## First Run

After installation, run the full build to generate the initial context snapshot:

```
/context:build .
```

The command runs five phases (explore → analyze → write → critique/fix → merge),
writing intermediate artefacts under `.context-engine/runs/<timestamp>/` and
merged compass blocks into each module's `CLAUDE.md`. When complete, a
`.phase4.done` sentinel file is written.

Check the result:

```bash
ls .context-engine/runs/
cat .context-engine/runs/<latest>/report.md   # run summary + per-module verdicts
find . -name CLAUDE.md -not -path '*/.git/*'  # merged compass files
```

Subsequent edits are tracked by the staleness hook. Re-run `/context:build .`
whenever you want a fresh snapshot, or rely on the scheduled refresh.

## Verifying the Install

```bash
# Check jq is available
jq --version

# Check flock is available
flock --version 2>/dev/null || echo "flock found (no --version flag on this platform)"

# Check claude CLI
claude --version

# Run plugin unit tests (no Claude API calls needed)
bash .claude/plugins/context-engine/tests/test_plugin.sh
```

All tests should report `N passed, 0 failed`.
