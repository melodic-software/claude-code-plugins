"""URL slugs and identifier helpers."""

import re
import unicodedata

_NON_WORD = re.compile(r"[^a-z0-9]+")


def ascii_fold(text):
    """Drop accents: 'Café' -> 'Cafe'."""
    normalized = unicodedata.normalize("NFKD", text)
    return normalized.encode("ascii", "ignore").decode("ascii")


def slugify(text, max_length=60):
    """Lowercase ASCII words joined by single dashes, at most max_length long."""
    folded = ascii_fold(text).lower()
    slug = re.sub(r"[^a-z0-9]+", "-", folded)
    slug = slug.strip("-")
    return slug[:max_length].rstrip("-")


def is_slug(text):
    return bool(text) and _NON_WORD.sub("-", text) == text and not text.startswith("-")


def unique_slug(text, taken):
    """slugify(text), with -2, -3, ... appended until it is not in taken."""
    base = slugify(text)
    candidate = base
    counter = 2
    while candidate in taken:
        candidate = "%s-%d" % (base, counter)
        counter += 1
    return candidate
