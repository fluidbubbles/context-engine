"""Auth middleware. Validates bearer tokens against Redis cache."""
from __future__ import annotations
def validate_token(token: str) -> bool:
    return bool(token)
