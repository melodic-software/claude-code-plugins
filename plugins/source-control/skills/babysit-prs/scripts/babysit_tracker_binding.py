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
    """The binding's label for `role`, trimmed, or `default` when no binding
    maps it or it is null.

    `read(path)` is the file's text, or None when the file is absent; its
    failures pass through. `records(text)` is the YAML parser's
    `dotted.key -> value` records, and raises on a document the parser
    rejects. The YAML file binds when it sets any `tracker` key. Raises
    `BindingError` when `tracker`, its `config` or its `role_labels` is no
    mapping, and on a role value the seam's `wit_role_label` rejects: one that
    is no string, is blank, `.` or `..`, or contains a comma, a double quote or
    a control character."""
    found = _records(read, records)
    roles = "tracker.config.role_labels"
    if found.get(roles, _NULL) != _NULL or _is_list(found, roles):
        raise BindingError(f"{YAML_PATH}: {roles} is not a mapping")
    key = f"{roles}.{role}"
    value = found.get(key, _NULL)
    if value == _NULL and not any(k.startswith(f"{key}.") for k in found):
        return default
    label = value.strip()
    if label in {"", ".", ".."} or _NOT_LABEL.search(value):
        raise BindingError(f"{YAML_PATH}: {key} is not a label")
    return label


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
    """The binding's `config.hold_states`, trimmed, in order, or () when no
    binding file is present or it lists none: the Work status states the tracker
    seam holds on in place of its defaults. `read` and `records` and the
    errors are `role_label`'s; a list the seam rejects (a scalar or mapping,
    a quoted null, or an entry that is blank, a null, quoted or not, or has a
    control character) raises `BindingError` too."""
    return _list(read, records, "hold_states")


def _list(
    read: Callable[[str], str | None],
    records: Callable[[str], Mapping[str, str]],
    name: str,
) -> tuple[str, ...]:
    found = _records(read, records)
    key = f"tracker.config.{name}"
    count = sum(k.startswith(f"{key}.") for k in found)
    items = tuple(found.get(f"{key}.{i}", "") for i in range(count))
    if found.get(key, _NULL) not in {_NULL, _EMPTY_SEQ} or any(
        v.strip() in _NO_ENTRY or _CONTROL.search(v) for v in items
    ):
        raise BindingError(f"{YAML_PATH}: {key} is not a list of labels")
    return tuple(v.strip() for v in items)


_PARSED: dict[tuple[Callable[[str], Mapping[str, str]], str], Mapping[str, str]] = {}


def _records(
    read: Callable[[str], str | None],
    records: Callable[[str], Mapping[str, str]],
) -> Mapping[str, str]:
    """The binding file's records, its literals marked (`_mark_literals`), or
    none when the file is absent. One process parses one text once: each parse
    is a child process, and every label lookup reads the same file."""
    text = read(YAML_PATH)
    if text is None:
        return {}
    marked = _mark_literals(text)
    found = _PARSED.get((records, marked))
    if found is None:
        found = _PARSED[records, marked] = records(marked)
    if "tracker" in found or _is_list(found, "tracker"):
        raise BindingError(f"{YAML_PATH}: tracker is not a mapping")
    config = "tracker.config"
    if found.get(config, _NULL) != _NULL or _is_list(found, config):
        raise BindingError(f"{YAML_PATH}: {config} is not a mapping")
    return found


def _is_list(found: Mapping[str, str], key: str) -> bool:
    """Whether any record sits under a list index of `key`."""
    return any(
        k.startswith(f"{key}.") and k[len(key) + 1 :].split(".")[0].isdigit()
        for k in found
    )


_CONTROL = re.compile("[\x00-\x1f\x7f-\x9f]")
_NOT_LABEL = re.compile('[\x00-\x1f\x7f-\x9f,"]')
_NO_ENTRY = frozenset({"", "null", "Null", "NULL", "~"})
_NULL = "\x02null"
_EMPTY_SEQ = "\x02[]"
_KEY = r"""(?:[A-Za-z0-9_-]+|"(?:[^"\\]|\\.)*"|'(?:[^']|'')*')"""
_LEAD = re.compile(rf"^ *(?:(?:- +)?{_KEY}[ \t]*:[ \t]+|- +)")
_NULL_VALUE = re.compile(r"^(?:null|Null|NULL|~)(?:[ \t]+#.*|[ \t]*)$")
_EMPTY_SEQ_VALUE = re.compile(r"^\[[ \t]*\][ \t]*(?:#.*)?$")


def _mark_literals(text: str) -> str:
    """`text` with each plain null scalar after `key:` or `- ` quoted as
    `_NULL` and each `[]` as `_EMPTY_SEQ`, as the seam's
    `wit_yaml_mark_literals` marks them: the parser cannot tell a quoted
    `"null"` or `'~'` from a null, and prints nothing for `[]`."""
    lines = text.removeprefix("\ufeff").split("\n")
    for i, line in enumerate(lines):
        line = line.removesuffix("\r")
        lead = _LEAD.match(line)
        value = line[lead.end() :] if lead else ""
        if lead and _NULL_VALUE.match(value):
            line = f'{line[: lead.end()]}"{_NULL}"'
        elif lead and _EMPTY_SEQ_VALUE.match(value):
            line = f'{line[: lead.end()]}"{_EMPTY_SEQ}"'
        lines[i] = line
    return "\n".join(lines)
