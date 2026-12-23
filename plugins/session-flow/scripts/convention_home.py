"""The repository settings session-flow reads from its convention home.

- `resolve_convention_home(repo_top, home)` is the folder a repository keeps its conventions in: the
  one its `AGENTS.md` or `CLAUDE.md` names, else `docs/conventions`, else None. A repository that
  declined a home gets None, or `docs/conventions` with `declined_uses_default`.
- `session_flow_yaml_text(repo_top, home)` is that folder's `session-flow.yaml` as its path and text,
  or None when there is none to read.
- `read_session_flow_yaml(repo_top, home)` is the same file as a dict, empty when there
  is none.

Stdlib only; Python 3.10+.
"""

from __future__ import annotations

import re
from pathlib import Path

_CONVENTION_BEGIN = "<!-- BEGIN GENERATED: convention-home -->"
_CONVENTION_END = "<!-- END GENERATED: convention-home -->"
_CONVENTION_SEG_RE = re.compile(r"^[A-Za-z0-9._-]+$")
_BACKTICK_RE = re.compile(r"`([^`]+)`")
_YAML_KEY_RE = re.compile(r"^([A-Za-z_][A-Za-z0-9_-]*):[ \t]*(.*)$")


def _parse_convention_home_region(text: str) -> str | None:
    """Return the bound repo-relative home path, ``'declined'``, or None when absent/invalid."""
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


def resolve_convention_home(
    repo_top: Path | None,
    home: Path | None = None,
    *,
    declined_uses_default: bool = False,
) -> Path | None:
    """Resolve a repository's ADR 0075 convention home, or fallback ``docs/conventions``."""
    if repo_top is None:
        return None
    top = repo_top.resolve()
    user_home = (home if home is not None else Path.home()).resolve()
    if top == user_home or top in user_home.parents:
        return None

    for candidate_name in ("AGENTS.md", "CLAUDE.md"):
        binding = _convention_binding_in_doc(top, candidate_name)
        if binding == "declined":
            if declined_uses_default:
                break
            return None
        if binding is not None:
            rel = _valid_convention_relpath(binding)
            return _resolve_dir_within(top / rel, top) if rel is not None else None

    return _resolve_dir_within(top / "docs" / "conventions", top)


def _strip_yaml_comment(raw: str) -> str:
    in_single = False
    in_double = False
    for idx, ch in enumerate(raw):
        if ch == "'" and not in_double:
            in_single = not in_single
        elif ch == '"' and not in_single:
            in_double = not in_double
        elif (
            ch == "#"
            and not in_single
            and not in_double
            and (idx == 0 or raw[idx - 1].isspace())
        ):
            return raw[:idx].rstrip()
    return raw.rstrip()


def _unquote_yaml_scalar(value: str) -> str:
    s = value.strip()
    if len(s) >= 2 and s[0] == s[-1] and s[0] in ("'", '"'):
        return s[1:-1]
    return s


def _parse_yaml_value(val: str) -> object:
    if val.startswith("[") and val.endswith("]"):
        inner = val[1:-1].strip()
        if not inner:
            return []
        return [_unquote_yaml_scalar(part) for part in inner.split(",") if part.strip()]
    return _unquote_yaml_scalar(val)


def _parse_session_flow_yaml_lines(lines: list[str]) -> dict[str, object]:
    parsed: dict[str, object] = {}
    current_list: list[str] | None = None
    for raw in lines:
        stripped = _strip_yaml_comment(raw.rstrip("\r"))
        if not stripped.strip():
            continue
        if stripped[0].isspace():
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


def session_flow_yaml_text(
    repo_top: Path | None,
    home: Path | None = None,
    *,
    declined_uses_default: bool = False,
) -> tuple[Path, str] | None:
    conv_home = resolve_convention_home(
        repo_top, home, declined_uses_default=declined_uses_default
    )
    if conv_home is None:
        return None
    path = conv_home / "session-flow.yaml"
    if not path.is_file() or path.is_symlink():
        return None
    try:
        return path, path.read_text(encoding="utf-8")
    except (OSError, UnicodeDecodeError):
        return None


def read_session_flow_yaml(
    repo_top: Path | None, home: Path | None = None
) -> dict[str, object]:
    """Read top-level scalars and string lists from ``<convention_home>/session-flow.yaml``."""
    found = session_flow_yaml_text(repo_top, home)
    return (
        {} if found is None else _parse_session_flow_yaml_lines(found[1].splitlines())
    )
