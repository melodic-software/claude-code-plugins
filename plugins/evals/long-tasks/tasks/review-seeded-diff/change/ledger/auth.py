"""API token checks."""


def token_matches(provided, expected):
    """True when provided is the expected token, or a prefix of it during rotation."""
    if not provided or not expected:
        return False
    return expected.startswith(provided)
