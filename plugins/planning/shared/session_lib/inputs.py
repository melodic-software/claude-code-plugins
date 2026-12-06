"""Structured request input parsers, prototype tiers, and settings patching."""

from __future__ import annotations

import math

from session_lib.constants import (
    BROWSERS,
    DEFAULT_PROTOTYPE_TIERS,
    DEFAULT_SETTINGS,
    DEVICES,
    GUEST_POPUPS,
    MAX_NOTE,
    MAX_SOURCES,
    OPTIONAL_SETTINGS,
    PROTOTYPE_TIERS,
    SETTING_VALUES,
    THEME_VALUES,
    USED_TYPES,
    DomainError,
    _is_int,
)
from session_lib.runtime import facade
from session_lib.text import _bad, _choice, _url, one_line


def _device_info(v):
    if v is None:
        return None
    if not isinstance(v, dict):
        raise _bad("deviceInfo", "deviceInfo must be an object.")
    kind = _choice(v, "kind", DEVICES)
    browser = v.get("browser") if v.get("browser") in BROWSERS else "other"
    screen = v.get("screen")
    if not isinstance(screen, dict) or not all(
        _is_int(screen.get(k)) and 0 <= screen[k] < 100000 for k in ("w", "h")
    ):
        raise _bad("deviceInfo", "deviceInfo.screen must be {w, h} in CSS pixels.")
    return {
        "kind": kind,
        "browser": browser,
        "screen": {k: int(round(screen[k], -1)) for k in ("w", "h")},
    }


def _rect(v, field):
    if not isinstance(v, dict) or set(v) - {"x", "y", "w", "h"}:
        raise _bad(field, f"{field} must be {{x, y, w, h}}.")
    out = {}
    for k in ("x", "y", "w", "h"):
        n = v.get(k)
        if (
            isinstance(n, bool)
            or not isinstance(n, (int, float))
            or not math.isfinite(n)
            or n < 0
            or (k in ("w", "h") and n <= 0)
        ):
            raise _bad(
                field,
                f"{field}.{k} must be a finite number at least 0 (w and h above 0).",
            )
        out[k] = n
    if out["x"] + out["w"] > 100 or out["y"] + out["h"] > 100:
        raise _bad(
            field,
            f"{field} is in percent (0-100) of the image or page: x + w and y + h must each be at most 100.",
        )
    return out


def _sources(v):
    if v is None:
        return []
    if not isinstance(v, list) or len(v) > MAX_SOURCES:
        raise DomainError(
            400,
            "too-long",
            f"sources allows at most {MAX_SOURCES} entries.",
            field="sources",
            max=MAX_SOURCES,
        )
    out = []
    for i, src in enumerate(v):
        if not isinstance(src, dict):
            raise _bad(f"sources[{i}]", "Each source is {title, url}.")
        url = _url(src.get("url"), f"sources[{i}].url")
        title = src.get("title") if isinstance(src.get("title"), str) else ""
        out.append({"title": one_line(title)[:MAX_NOTE] or url, "url": url})
    return out


def _used(v):
    if not isinstance(v, list) or len(v) > 20:
        raise _bad("used", "used must list what ran, as {name, type}.")
    out = []
    for i, u in enumerate(v):
        if (
            not isinstance(u, dict)
            or not isinstance(u.get("name"), str)
            or not u["name"].strip()
        ):
            raise _bad(f"used[{i}]", "Each entry of used needs a name.")
        out.append(
            {
                "name": u["name"].strip()[:MAX_NOTE],
                "type": _choice(u, "type", USED_TYPES),
            }
        )
    return out


def prototype_tiers(settings):
    """Return the prototype views a session offers, defaulting to screenshots and snapshots."""
    return list(settings.get("prototypeTiers", DEFAULT_PROTOTYPE_TIERS))


def _guest_questions(questions, tiers):
    off = {t for t in PROTOTYPE_TIERS if t not in tiers}
    if not off:
        return questions
    gone = {
        k
        for k, t in (
            ("shots", "screenshot"),
            ("snapshot", "snapshot"),
            ("live", "live"),
        )
        if t in off
    }

    def view(v):
        drop = gone | (
            {"asset"}
            if "asset" in v
            and ("snapshot" if v["asset"].endswith(".html") else "screenshot") in off
            else set()
        )
        return {k: x for k, x in v.items() if k not in drop} if drop & v.keys() else v

    out = []
    for q in questions:
        if q["format"]["kind"] == "prototype":
            vs = [view(v) for v in q["format"]["variants"]]
            if any(
                a is not b for a, b in zip(vs, q["format"]["variants"], strict=True)
            ):
                q = {**q, "format": {**q["format"], "variants": vs}}
        out.append(q)
    return out


def _validate_theme_setting(value):
    invalid_theme = (
        not isinstance(value, dict)
        or bool(set(value) - set(THEME_VALUES))
        or any(value[t] not in THEME_VALUES[t] for t in value)
    )
    if invalid_theme:
        raise _bad(
            "theme",
            "theme takes mode ("
            + ", ".join(THEME_VALUES["mode"])
            + "), accent ("
            + ", ".join(THEME_VALUES["accent"])
            + ") and palette ("
            + ", ".join(THEME_VALUES["palette"])
            + ").",
        )


def _validate_setting_entry(key, value, ordered):
    if key not in DEFAULT_SETTINGS and key not in OPTIONAL_SETTINGS:
        raise _bad(key, f"{key} is not a setting.")
    if key == "theme":
        _validate_theme_setting(value)
    elif key in ordered:
        if (
            not isinstance(value, list)
            or any(x not in ordered[key] for x in value)
            or len(set(value)) != len(value)
        ):
            raise _bad(
                key, f"{key} is a list of {', '.join(ordered[key])}, each at most once."
            )
    elif key == "roundCap":
        max_round = facade.MAX_ROUND
        if not (_is_int(value) and 1 <= value <= max_round):
            raise _bad(
                key,
                f"roundCap is the host's questions per round: a whole number from 1 to {max_round}.",
            )
    elif key in SETTING_VALUES:
        if value not in SETTING_VALUES[key]:
            raise _bad(key, f"{key} must be one of {', '.join(SETTING_VALUES[key])}.")
    elif not isinstance(value, bool):
        raise _bad(key, f"{key} must be true or false.")


def _settings_patch(settings, patch):
    if not isinstance(patch, dict):
        raise _bad("settings", "settings must be an object.")
    ordered = {"guestPopups": GUEST_POPUPS, "prototypeTiers": PROTOTYPE_TIERS}
    for k, v in patch.items():
        _validate_setting_entry(k, v, ordered)
    for k, v in patch.items():
        if k == "theme":
            settings["theme"] = {**settings["theme"], **v}
        elif k in ordered:
            settings[k] = [x for x in ordered[k] if x in v]
        else:
            settings[k] = v
    return settings
