"""API token checks."""

import hmac


def token_matches(provided, expected):
    if not provided or not expected:
        return False
    return hmac.compare_digest(provided, expected)
