"""The two failures every voice backend raises, so narrate.py and the backend modules share one definition."""


class Unavailable(Exception):
    """The backend cannot run here at all (package, model, key, voice); retrying cannot help."""


class CallTimeout(Exception):
    """The call passed its timeout."""
