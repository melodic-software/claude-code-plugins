from __future__ import annotations

import json
import re
from pathlib import Path
from typing import cast

DEFAULT_HOME = Path("docs") / "conventions"
_CONVENTION_BEGIN = "<!-- BEGIN GENERATED: convention-home -->"
_CONVENTION_END = "<!-- END GENERATED: convention-home -->"
_CONVENTION_SEG_RE = re.compile(r"^[A-Za-z0-9._-]+$")
_BACKTICK_RE = re.compile(r"`([^`]+)`")
_YAML_QUOTED = r"""'(?:[^']|'')*'|"(?:[^"\\]|\\.)*\""""
_YAML_QUOTED_RE = re.compile(_YAML_QUOTED)
_YAML_FLOW_ITEM_RE = re.compile(rf"\s*(?:{_YAML_QUOTED}|[^,]+)")
_YAML_KEY_RE = re.compile(r"^([A-Za-z_][A-Za-z0-9_-]*):[ \t]*(.*)$")


def _parse_convention_home_region(text: str) -> str | None:
    in_region = False
    found: str | None = None
    saw_declined = False
    for raw in text.splitlines():
        line = raw.lstrip("\ufeff").rstrip("\r").strip()
        if line == _CONVENTION_BEGIN:
            if in_region:
                return None
            in_region = True
            continue
        if line == _CONVENTION_END:
            if not in_region:
                return None
            if saw_declined and found is not None:
                return None
            return "declined" if saw_declined else found
        if not in_region:
            continue
        if line == "declined":
            saw_declined = True
            continue
        match = _BACKTICK_RE.search(line)
        if match:
            if found is not None:
                return None
            found = match.group(1)
    return None


def _valid_convention_relpath(token: str) -> Path | None:
    cleaned = token.rstrip("/")
    if not cleaned or cleaned.startswith(("/", "~")) or "\\" in cleaned:
        return None
    parts = cleaned.split("/")
    for seg in parts:
        if not seg or not _CONVENTION_SEG_RE.fullmatch(seg):
            return None
        lower = seg.rstrip(".").lower()
        if seg in (".", "..") or lower == ".git":
            return None
    return Path(*parts)


def _resolve_dir_within(target: Path, top: Path) -> Path | None:
    if not target.is_dir() or target.is_symlink():
        return None
    try:
        resolved = target.resolve()
    except (OSError, RuntimeError):
        return None
    return resolved if resolved.is_relative_to(top) else None


def _convention_binding_in_doc(top: Path, candidate_name: str) -> str | None:
    doc = top / candidate_name
    if not doc.is_file() or doc.is_symlink():
        return None
    try:
        text = doc.read_text(encoding="utf-8")
    except (OSError, UnicodeDecodeError):
        return None
    non_blank = [ln.strip() for ln in text.splitlines() if ln.strip()]
    if candidate_name == "CLAUDE.md" and non_blank == ["@AGENTS.md"]:
        return None
    return _parse_convention_home_region(text)


def _automation_home_dir(top: Path) -> tuple[bool, Path | None]:
    auto_file = top / "automation.json"
    if not auto_file.is_file() or auto_file.is_symlink():
        return (False, None)
    try:
        loaded: object = json.loads(auto_file.read_text(encoding="utf-8"))
    except (OSError, UnicodeDecodeError, json.JSONDecodeError):
        return (False, None)
    if not isinstance(loaded, dict):
        return (False, None)
    doc = cast(dict[object, object], loaded)
    conv_obj: object = doc.get("conventions")
    if not isinstance(conv_obj, dict):
        return (False, None)
    conv = cast(dict[object, object], conv_obj)
    if "home" not in conv or conv["home"] is None:
        return (False, None)
    raw: object = conv["home"]
    if not isinstance(raw, str):
        return (True, None)
    rel = _valid_convention_relpath(raw)
    if rel is None:
        return (True, None)
    return (True, _resolve_dir_within(top / rel, top))


def convention_home_dir(top: Path, when_declined: Path | None = None) -> Path | None:
    bound, auto_dir = _automation_home_dir(top)
    if bound:
        return auto_dir
    for candidate_name in ("AGENTS.md", "CLAUDE.md"):
        binding = _convention_binding_in_doc(top, candidate_name)
        if binding == "declined":
            return when_declined
        if binding is not None:
            rel = _valid_convention_relpath(binding)
            return _resolve_dir_within(top / rel, top) if rel is not None else None
    return top / DEFAULT_HOME


def resolve_convention_home(
    repo_top: Path | None, home: Path | None = None
) -> Path | None:
    if repo_top is None:
        return None
    top = repo_top.resolve()
    user_home = (home if home is not None else Path.home()).resolve()
    if top == user_home or top in user_home.parents:
        return None

    folder = convention_home_dir(top)
    return _resolve_dir_within(folder, top) if folder is not None else None


def _strip_yaml_comment(raw: str) -> str:
    idx = 0
    while idx < len(raw):
        if raw[idx] in "'\"" and raw[:idx].rstrip()[-1:] in ("", ":", "-", "[", ","):
            quoted = _YAML_QUOTED_RE.match(raw, idx)
            if quoted:
                idx = quoted.end()
                continue
        if raw[idx] == "#" and (idx == 0 or raw[idx - 1].isspace()):
            return raw[:idx].rstrip()
        idx += 1
    return raw.rstrip()


def _unquote_yaml_scalar(value: str) -> str:
    s = value.strip()
    if len(s) >= 2 and s[0] == s[-1] and s[0] in ("'", '"'):
        return s[1:-1]
    return s


def _parse_yaml_value(val: str) -> object:
    if val.startswith("[") and val.endswith("]"):
        parts = _YAML_FLOW_ITEM_RE.findall(val[1:-1])
        return [_unquote_yaml_scalar(part) for part in parts if part.strip()]
    return _unquote_yaml_scalar(val)


def _parse_session_flow_yaml_lines(lines: list[str]) -> dict[str, object]:
    parsed: dict[str, object] = {}
    current_list: list[str] | None = None
    for raw in lines:
        stripped = _strip_yaml_comment(raw.rstrip("\r"))
        if not stripped.strip():
            continue
        if stripped[0].isspace() or stripped.split()[0] == "-":
            item_text = stripped.lstrip()
            if current_list is not None and item_text.startswith("-"):
                rest = item_text[1:].strip()
                if rest:
                    current_list.append(_unquote_yaml_scalar(rest))
            continue
        current_list = None
        match = _YAML_KEY_RE.match(stripped)
        if not match:
            continue
        key, val = match.group(1), match.group(2).strip()
        if not val:
            parsed[key] = current_list = []
        else:
            parsed[key] = _parse_yaml_value(val)
    return parsed


def read_session_flow_yaml(
    repo_top: Path | None, home: Path | None = None
) -> dict[str, object]:
    conv_home = resolve_convention_home(repo_top, home)
    if conv_home is None:
        return {}
    cfg_path = conv_home / "session-flow.yaml"
    if not cfg_path.is_file() or cfg_path.is_symlink():
        return {}
    try:
        lines = cfg_path.read_text(encoding="utf-8").splitlines()
    except (OSError, UnicodeDecodeError):
        return {}
    return _parse_session_flow_yaml_lines(lines)
