#!/usr/bin/env python3
from __future__ import annotations

import re
from collections.abc import Callable, Mapping

YAML_PATH = "docs/conventions/work-items.yaml"
PATHS = ("config/work-items.yaml", YAML_PATH)


class BindingError(ValueError):
    pass


def role_label(
    read: Callable[[str], str | None],
    records: Callable[[str], Mapping[str, str]],
    role: str,
    default: str,
) -> str:
    found, matched = _records(read, records)
    roles = "tracker.config.role_labels"
    if found.get(roles, _NULL) != _NULL or _is_list(found, roles):
        raise BindingError(f"{matched}: {roles} is not a mapping")
    key = f"{roles}.{role}"
    value = found.get(key, _NULL)
    if value == _NULL and not any(k.startswith(f"{key}.") for k in found):
        return default
    label = value.strip()
    if label in {"", ".", ".."} or _NOT_LABEL.search(value):
        raise BindingError(f"{matched}: {key} is not a label")
    return label


def merge_hold_labels(
    read: Callable[[str], str | None],
    records: Callable[[str], Mapping[str, str]],
) -> tuple[str, ...]:
    return _list(read, records, "merge_hold_labels")


def hold_labels(
    read: Callable[[str], str | None],
    records: Callable[[str], Mapping[str, str]],
) -> tuple[str, ...]:
    return _list(read, records, "hold_labels")


def hold_states(
    read: Callable[[str], str | None],
    records: Callable[[str], Mapping[str, str]],
) -> tuple[str, ...]:
    return _list(read, records, "hold_states")


def _list(
    read: Callable[[str], str | None],
    records: Callable[[str], Mapping[str, str]],
    name: str,
) -> tuple[str, ...]:
    found, matched = _records(read, records)
    key = f"tracker.config.{name}"
    count = sum(k.startswith(f"{key}.") for k in found)
    items = tuple(found.get(f"{key}.{i}", "") for i in range(count))
    if found.get(key, _NULL) not in {_NULL, _EMPTY_SEQ} or any(
        v.strip() in _NO_ENTRY or _CONTROL.search(v) for v in items
    ):
        raise BindingError(f"{matched}: {key} is not a list of labels")
    return tuple(v.strip() for v in items)


_PARSED: dict[tuple[Callable[[str], Mapping[str, str]], str], Mapping[str, str]] = {}


def _records(
    read: Callable[[str], str | None],
    records: Callable[[str], Mapping[str, str]],
) -> tuple[Mapping[str, str], str]:
    text: str | None = None
    matched = PATHS[0]
    for path in PATHS:
        text = read(path)
        if text is not None:
            matched = path
            break
    if text is None:
        return {}, matched
    marked = _mark_literals(text)
    found = _PARSED.get((records, marked))
    if found is None:
        found = _PARSED[records, marked] = records(marked)
    if "tracker" in found or _is_list(found, "tracker"):
        raise BindingError(f"{matched}: tracker is not a mapping")
    config = "tracker.config"
    if found.get(config, _NULL) != _NULL or _is_list(found, config):
        raise BindingError(f"{matched}: {config} is not a mapping")
    return found, matched


def _is_list(found: Mapping[str, str], key: str) -> bool:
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
