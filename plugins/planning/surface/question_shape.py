import re

WITHHELD = re.compile(r"\s*Withheld:")
MARKER = re.compile(r"\(recommended\)", re.IGNORECASE)


def withheld(rec):
    return bool(WITHHELD.match(str(rec or "")))


def _norm(s):
    return (
        re.sub(r"\s+", " ", MARKER.sub(" ", str(s or "")))
        .strip()
        .casefold()
        .rstrip(".,;:!?")
        .strip()
    )


def _within(needle, hay):
    return re.search(rf"(?<!\w){re.escape(needle)}(?!\w)", hay) is not None


def restates(alt_text, rec):
    if withheld(rec):
        return False
    r, a = _norm(rec), _norm(alt_text)
    return bool(r and a and (_within(r, a) or _within(a, r)))
