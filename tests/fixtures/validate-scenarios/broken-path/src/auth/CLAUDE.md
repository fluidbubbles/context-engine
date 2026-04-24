<!-- context-engine:begin version=1 generated=2026-04-19T14:00:00Z -->
# auth — compass

## What this module does
Validates bearer tokens.

## Quick commands
```bash
pytest tests/auth/
```

## Key files
- `middleware.py` — token validation
- `config.py` — expiry constants
- `nonexistent.py` — fake path (validator must flag)

## Non-obvious patterns
- DEFAULT_EXPIRY is load-bearing.

## Cross-module deps
- Imports from: `src/cache` (redis client)
- Consumed by: `src/api` (route handlers)

## See also
- `src/cache/CLAUDE.md`
<!-- context-engine:end -->
