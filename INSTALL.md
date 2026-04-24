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

## Scheduled refresh

The edit-aware hook marks stale modules but does not refresh them on its own.
Two options:

**If you have the `/schedule` skill** (ships with the `superpowers` plugin):

```
/schedule every 30 minutes: /context:refresh .
```

`/schedule list` to view, `/schedule cancel <id>` to remove.

**Plain cron** (no extra plugin needed):

```bash
crontab -e
# then add:
*/30 * * * * cd /absolute/path/to/repo && claude -p "/context:refresh ." > /tmp/context-engine-refresh.log 2>&1
```

Use `/context:build .` only for the initial bootstrap or a full manual rebuild.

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

## Uninstall

### Remove the plugin

```bash
claude plugin uninstall context-engine@context-engine
claude plugin marketplace remove context-engine
```

For a manual install, delete the clone and remove the `enabledPlugins` entry.

### Remove generated artefacts from a target repo

The plugin writes into each repo where you ran `/context:build`:

- `.context-engine/` — all run artefacts, staleness state, config overrides.
  Safe to `rm -rf`.
- Generated compass blocks inside each `CLAUDE.md`, delimited by
  `<!-- context-engine:begin -->` / `<!-- context-engine:end -->`. Human prose
  outside these markers is untouched, so removing the block is a clean revert.

To strip compass blocks from every `CLAUDE.md` in a repo:

```bash
find . -name CLAUDE.md -not -path '*/.git/*' -exec \
  perl -i -0777 -pe 's/<!-- context-engine:begin -->.*?<!-- context-engine:end -->\n?//gs' {} \;
```

## Troubleshooting

### "Edits aren't marking modules stale"

The staleness hook fails open — it exits 0 on any error rather than blocking
the editor. Check:

```bash
cat /path/to/repo/.context-engine/hook-errors.log   # last errors, if any
jq . /path/to/repo/.context-engine/staleness.json   # current stale set
```

Top causes:
- `jq` not on `PATH` — install it.
- Hook not registered. Run `claude plugin list` and confirm context-engine
  is enabled. For manual installs, verify `enabledPlugins` is set in
  `settings.json`.
- Edit happened outside a repo with `.context-engine/`. The hook is a no-op
  unless `/context:build` has been run at least once in that repo.

### "`/context:build` fails partway"

Artefacts are preserved under `.context-engine/runs/<timestamp>/`. Resume
with:

```
/context:build . --resume <timestamp>
```

If a phase marker shows `.phase0.failed` or `.phase3.failed`, run
`/context:debug <phase>` to surface the underlying error before resuming.

### "Compass blocks are wrong or stale"

Re-run for a single module with `/context:debug analyze <module>`, then
`/context:debug review <module>`. No full rebuild needed.

### "I want to re-run from scratch"

```bash
rm -rf .context-engine
# then strip compass blocks using the perl one-liner above
/context:build .
```
