"""The two failures every voice backend raises, so narrate.py and the backend modules share one definition."""


class UnavailableError(Exception):
    """The backend cannot run here at all (package, model, key, voice); retrying cannot help."""


class CallTimeoutError(Exception):
    """The call passed its timeout."""


Unavailable = UnavailableError
CallTimeout = CallTimeoutError
