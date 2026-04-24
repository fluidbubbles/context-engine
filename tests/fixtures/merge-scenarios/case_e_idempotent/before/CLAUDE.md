# Module history

Originally written in 2024. Some human context above.

<!-- context-engine:begin version=1 generated=2026-04-19T14:00:00Z -->
# auth — compass

## What this module does
Validates bearer tokens against a Redis cache.

## Quick commands
```bash
pytest tests/auth/
ruff check src/auth/
```

## Key files
- `middleware.py` — token validation
- `config.py` — expiry constants

## Non-obvious patterns
- DEFAULT_EXPIRY is load-bearing; tests assume 8h.

## Cross-module deps
- Imports from: `src/cache` (redis client)
- Consumed by: `src/api` (route handlers)

## See also
- `src/cache/CLAUDE.md`
<!-- context-engine:end -->

## Human prose below the block.
This paragraph must be byte-identical after merge.
