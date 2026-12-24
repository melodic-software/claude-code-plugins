class UnavailableError(Exception):
    pass


class CallTimeoutError(Exception):
    pass


Unavailable = UnavailableError
CallTimeout = CallTimeoutError
