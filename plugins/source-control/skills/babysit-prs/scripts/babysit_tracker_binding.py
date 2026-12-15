#!/usr/bin/env python3
"""The work-item tracker binding, as every babysit script reads it.

The binding is the `tracker` mapping of `YAML_PATH` (the work-items seam's
CONTRACT.md "Setup (binding file)"). A repository root `.work-item-tracker.json`
no longer binds: `/work-items:setup apply` copies it into `YAML_PATH`. The
babysit scripts read the binding from the default branch (the admission label at
the pull request's base branch), at the default convention home
`docs/conventions`, where they read `pr-pipeline.yaml` too.
"""

from __future__ import annotations

import re
from collections.abc import Callable, Mapping

YAML_PATH = "docs/conventions/work-items.yaml"
PATHS = (YAML_PATH,)


class BindingError(ValueError):
    """A binding file the reader cannot use."""


def role_label(
    read: Callable[[str], str | None],
    records: Callable[[str], Mapping[str, str]],
    role: str,
    default: str,
) -> str:
    """The binding's label for `role`, or `default` when no binding maps it
    to a non-blank string.

    `read(path)` is the file's text, or None when the file is absent; its
    failures pass through. `records(text)` is the YAML parser's
    `dotted.key -> value` records, and raises on a document the parser
    rejects. The YAML file binds when it sets any `tracker` key. Raises
    `BindingError` when `tracker` is a scalar."""
    text = read(YAML_PATH)
    if text is None:
        return default
    found = records(text)
    if "tracker" in found:
        raise BindingError(f"{YAML_PATH}: tracker is not a mapping")
    return _label(found.get(f"tracker.config.role_labels.{role}"), default)


def merge_hold_labels(
    read: Callable[[str], str | None],
    records: Callable[[str], Mapping[str, str]],
) -> tuple[str, ...]:
    """The binding's `config.merge_hold_labels`, in order, or () when no
    binding file is present or it lists none. `read`, `records` and the
    errors are `hold_states`'."""
    return _list(read, records, "merge_hold_labels")


def hold_labels(
    read: Callable[[str], str | None],
    records: Callable[[str], Mapping[str, str]],
) -> tuple[str, ...]:
    """The binding's `config.hold_labels`, in order, or () when no binding
    file is present or it lists none: the labels the tracker seam holds on in
    place of its defaults. `read`, `records` and the errors are
    `hold_states`'."""
    return _list(read, records, "hold_labels")


def hold_states(
    read: Callable[[str], str | None],
    records: Callable[[str], Mapping[str, str]],
) -> tuple[str, ...]:
    """The binding's `config.hold_states`, in order, or () when no binding
    file is present or it lists none: the Work status states the tracker
    seam holds on in place of its defaults. `read` and `records` and the
    errors are `role_label`'s; a list the seam rejects (a scalar or mapping,
    a quoted null, or a null, blank or control-character entry) raises
    `BindingError` too."""
    return _list(read, records, "hold_states")


def _list(
    read: Callable[[str], str | None],
    records: Callable[[str], Mapping[str, str]],
    name: str,
) -> tuple[str, ...]:
    text = read(YAML_PATH)
    if text is None:
        return ()
    found = records(_mark_nulls(text))
    if "tracker" in found:
        raise BindingError(f"{YAML_PATH}: tracker is not a mapping")
    key = f"tracker.config.{name}."
    if found.get(key[:-1], _NULL) != _NULL or any(
        not k[len(key) :].isdigit() or not v.strip() or _CONTROL.search(v)
        for k, v in found.items()
        if k.startswith(key)
    ):
        raise BindingError(
            f"{YAML_PATH}: tracker.config.{name} is not a list of labels"
        )
    items = sorted(
        (int(k[len(key) :]), v)
        for k, v in found.items()
        if k.startswith(key) and k[len(key) :].isdigit()
    )
    return tuple(v for _, v in items)


_CONTROL = re.compile("[\x00-\x1f\x7f-\x9f]")
_NULL = "\x02null"
_KEY = r"""(?:[A-Za-z0-9_-]+|"(?:[^"\\]|\\.)*"|'(?:[^']|'')*')"""
_LEAD = re.compile(rf"^ *(?:(?:- +)?{_KEY}[ \t]*:[ \t]+|- +)")
_NULL_VALUE = re.compile(r"^(?:null|Null|NULL|~)(?:[ \t]+#.*|[ \t]*)$")


def _mark_nulls(text: str) -> str:
    """`text` with each plain null scalar after `key:` or `- ` quoted as
    `_NULL`, as the seam's `wit_yaml_mark_literals` marks it, so a quoted
    `"null"` or `'~'` stays a string the parser cannot tell apart otherwise."""
    lines = text.removeprefix("\ufeff").split("\n")
    for i, line in enumerate(lines):
        line = line.removesuffix("\r")
        lead = _LEAD.match(line)
        if lead and _NULL_VALUE.match(line[lead.end() :]):
            line = f'{line[: lead.end()]}"{_NULL}"'
        lines[i] = line
    return "\n".join(lines)


def _label(value: object, default: str) -> str:
    return value.strip() if isinstance(value, str) and value.strip() else default
