#!/usr/bin/env python3
"""Scan repository linter, formatter, static-analysis, and security-scanner config files for rule disables, ignores, allowlists, and path exclusions.

Usage:
  config-exclusion-scan.py [--repo <dir>] [--json] [--unattended] [--help]

Read-only Stage 1 scanner: discovers standard tool config files through git-tracked,
.gitignore-aware listing (never walking gitignored directories) and extracts structured
exclusion entries with adjacent-comment justification status.

Exit 0 on success; 2 for a usage error or unreadable --repo.
"""

from __future__ import annotations

import importlib.machinery
import importlib.util
import json
import os
import re
import shutil
import subprocess
import sys
import time
from dataclasses import dataclass
from pathlib import Path
from typing import Any

MIN_PYTHON = (3, 9)
PRUNE_DIRS = frozenset(
    {".git", "node_modules", ".venv", "venv", "target", "dist", "build", "__pycache__"}
)

CONFIG_TOOL_BY_NAME: dict[str, tuple[str, str]] = {
    ".shellcheckrc": ("shellcheck", "rc"),
    "zizmor.yml": ("zizmor", "yaml"),
    "zizmor.yaml": ("zizmor", "yaml"),
    "ruff.toml": ("ruff", "toml"),
    ".ruff.toml": ("ruff", "toml"),
    "pyproject.toml": ("pyproject", "toml"),
    "typos.toml": ("typos", "toml"),
    "_typos.toml": ("typos", "toml"),
    ".typos.toml": ("typos", "toml"),
    ".gitleaks.toml": ("gitleaks", "toml"),
    "gitleaks.toml": ("gitleaks", "toml"),
    ".markdownlint.yaml": ("markdownlint", "yaml"),
    ".markdownlint.yml": ("markdownlint", "yaml"),
    ".markdownlint-cli2.yaml": ("markdownlint", "yaml"),
    ".markdownlint-cli2.yml": ("markdownlint", "yaml"),
    ".markdownlint.json": ("markdownlint", "jsonc"),
    ".markdownlint.jsonc": ("markdownlint", "jsonc"),
    ".markdownlint-cli2.jsonc": ("markdownlint", "jsonc"),
    "biome.json": ("biome", "jsonc"),
    "biome.jsonc": ("biome", "jsonc"),
    ".eslintrc.json": ("eslint", "jsonc"),
    ".eslintrc.yml": ("eslint", "yaml"),
    ".eslintrc.yaml": ("eslint", "yaml"),
    "pyrightconfig.json": ("pyright", "jsonc"),
    ".golangci.yml": ("golangci-lint", "yaml"),
    ".golangci.yaml": ("golangci-lint", "yaml"),
    ".rubocop.yml": ("rubocop", "yaml"),
    ".checkov.yaml": ("checkov", "yaml"),
    ".checkov.yml": ("checkov", "yaml"),
    ".trivy.yaml": ("trivy", "yaml"),
    ".trivy.yml": ("trivy", "yaml"),
    ".trivyignore.yaml": ("trivy", "yaml"),
    ".trivyignore.yml": ("trivy", "yaml"),
    ".editorconfig": ("editorconfig", "ini"),
    ".flake8": ("flake8", "ini"),
    "setup.cfg": ("flake8", "ini"),
    "mypy.ini": ("mypy", "ini"),
    ".mypy.ini": ("mypy", "ini"),
    ".pylintrc": ("pylint", "ini"),
    ".eslintignore": ("eslint", "ignore"),
    ".prettierignore": ("prettier", "ignore"),
    ".trivyignore": ("trivy", "ignore"),
    ".gitleaksignore": ("gitleaks", "ignore"),
    ".semgrepignore": ("semgrep", "ignore"),
}

SEPARATORS = " \t:-/#*,;.>" + chr(0x2013) + chr(0x2014)


@dataclass(frozen=True)
class ExclusionRecord:
    file: str
    line: int
    tool: str
    kind: str
    rules: list[str]
    target: str | None
    reason: str | None

    @property
    def justified(self) -> bool:
        return self.reason is not None

    def to_dict(self) -> dict[str, Any]:
        return {
            "file": self.file,
            "line": self.line,
            "tool": self.tool,
            "kind": self.kind,
            "rules": self.rules,
            "target": self.target,
            "justified": self.justified,
            "reason": self.reason,
        }


@dataclass(frozen=True)
class _LineSite:
    rel: str
    line_no: int
    tool: str
    reason: str | None


@dataclass(frozen=True)
class _ScanTarget:
    rel: str
    tool: str
    lines: list[str]


@dataclass(frozen=True)
class _YamlKv:
    site: _LineSite
    indent: int
    key: str
    val: str
    parent_keys: list[str]


@dataclass(frozen=True)
class _JsoncWalk:
    rel: str
    tool: str
    lines: list[str]
    records: list[ExclusionRecord]


class UsageError(Exception):
    pass


def _clean_reason(text: str) -> str | None:
    cleaned = text.strip().strip(SEPARATORS).strip()
    return cleaned if re.search(r"[^\W\d_]", cleaned) else None


def _hash_inline_comment(line: str) -> str | None:
    in_single = False
    in_double = False
    escaped = False
    for idx, ch in enumerate(line):
        if escaped:
            escaped = False
            continue
        if ch == "\\" and in_double:
            escaped = True
            continue
        if ch == "'" and not in_double:
            in_single = not in_single
            continue
        if ch == '"' and not in_single:
            in_double = not in_double
            continue
        if (
            ch == "#"
            and not in_single
            and not in_double
            and (idx == 0 or line[idx - 1].isspace())
        ):
            return _clean_reason(line[idx + 1 :])
    return None


def _slash_inline_comment(line: str) -> str | None:
    in_double = False
    escaped = False
    i = 0
    while i < len(line):
        ch = line[i]
        if escaped:
            escaped = False
            i += 1
            continue
        if ch == "\\" and in_double:
            escaped = True
            i += 1
            continue
        if ch == '"':
            in_double = not in_double
            i += 1
            continue
        if not in_double and line.startswith("//", i):
            return _clean_reason(line[i + 2 :])
        if not in_double and line.startswith("/*", i):
            end = line.find("*/", i + 2)
            body = line[i + 2 : end] if end >= 0 else line[i + 2 :]
            return _clean_reason(body)
        i += 1
    return None


def _preceding_comment(lines: list[str], index: int, style: str) -> str | None:
    collected: list[str] = []
    pos = index - 1
    while pos >= 0:
        stripped = lines[pos].strip()
        if not stripped:
            break
        if style == "hash" and stripped.startswith("#"):
            text = _clean_reason(stripped.lstrip("#"))
            if text:
                collected.append(text)
            pos -= 1
            continue
        if style == "slash" and stripped.startswith("//"):
            text = _clean_reason(stripped.lstrip("/"))
            if text:
                collected.append(text)
            pos -= 1
            continue
        break
    if not collected:
        return None
    collected.reverse()
    return " ".join(collected)


def _reason_at(lines: list[str], index: int, style: str) -> str | None:
    inline = (
        _slash_inline_comment(lines[index])
        if style == "slash"
        else _hash_inline_comment(lines[index])
    )
    if inline:
        return inline
    return _preceding_comment(lines, index, style)


def _strip_hash_comment(line: str) -> str:
    in_single = False
    in_double = False
    escaped = False
    for idx, ch in enumerate(line):
        if escaped:
            escaped = False
            continue
        if ch == "\\" and in_double:
            escaped = True
            continue
        if ch == "'" and not in_double:
            in_single = not in_single
            continue
        if ch == '"' and not in_single:
            in_double = not in_double
            continue
        if (
            ch == "#"
            and not in_single
            and not in_double
            and (idx == 0 or line[idx - 1].isspace())
        ):
            return line[:idx]
    return line


def _extract_quoted_items(text: str) -> list[str]:
    return [
        m.group(1) or m.group(2) for m in re.finditer(r'"([^"]+)"|\'([^\']+)\'', text)
    ]


def _scan_rc(rel: str, tool: str, lines: list[str]) -> list[ExclusionRecord]:
    records: list[ExclusionRecord] = []
    for idx, raw in enumerate(lines):
        code = _strip_hash_comment(raw).strip()
        match = re.match(r"^disable\s*=\s*(.+)$", code)
        if not match:
            continue
        rules = [
            r.strip() for r in re.split(r"[\s,]+", match.group(1).strip()) if r.strip()
        ]
        if rules:
            records.append(
                ExclusionRecord(
                    rel,
                    idx + 1,
                    tool,
                    "rule-disable",
                    rules,
                    None,
                    _reason_at(lines, idx, "hash"),
                )
            )
    return records


def _scan_ignore_file(rel: str, tool: str, lines: list[str]) -> list[ExclusionRecord]:
    records: list[ExclusionRecord] = []
    for idx, raw in enumerate(lines):
        stripped = raw.strip()
        if not stripped or stripped.startswith("#"):
            continue
        entry = _strip_hash_comment(raw).strip()
        if not entry:
            continue
        if tool == "trivy" and re.match(
            r"^(?:CVE|GHSA|AVD|DS|KSV|AWS|GCP|AZU)-", entry, re.IGNORECASE
        ):
            records.append(
                ExclusionRecord(
                    rel,
                    idx + 1,
                    tool,
                    "rule-disable",
                    [entry],
                    None,
                    _reason_at(lines, idx, "hash"),
                )
            )
        else:
            records.append(
                ExclusionRecord(
                    rel,
                    idx + 1,
                    tool,
                    "path-exclusion",
                    [],
                    entry,
                    _reason_at(lines, idx, "hash"),
                )
            )
    return records


def _scan_ini(rel: str, tool: str, lines: list[str]) -> list[ExclusionRecord]:
    records: list[ExclusionRecord] = []
    for idx, raw in enumerate(lines):
        code = _strip_hash_comment(raw).strip()
        if not code or code.startswith("["):
            continue
        if tool == "editorconfig":
            match = re.match(
                r"^dotnet_diagnostic\.([A-Za-z0-9_.-]+)\.severity\s*=\s*none\b",
                code,
                re.IGNORECASE,
            )
            if match:
                records.append(
                    ExclusionRecord(
                        rel,
                        idx + 1,
                        tool,
                        "rule-disable",
                        [match.group(1)],
                        None,
                        _reason_at(lines, idx, "hash"),
                    )
                )
            continue
        match = re.match(r"^([A-Za-z0-9_.-]+)\s*=\s*(.+)$", code)
        if not match:
            continue
        key, val = match.group(1).lower(), match.group(2).strip()
        if key in ("ignore", "extend-ignore", "disable", "disable_error_code"):
            rules = [r.strip() for r in re.split(r"[\s,]+", val) if r.strip()]
            if rules:
                records.append(
                    ExclusionRecord(
                        rel,
                        idx + 1,
                        tool,
                        "rule-disable",
                        rules,
                        None,
                        _reason_at(lines, idx, "hash"),
                    )
                )
        elif key in ("exclude", "ignore-paths"):
            targets = [t.strip() for t in re.split(r"[\s,]+", val) if t.strip()]
            reason = _reason_at(lines, idx, "hash")
            records.extend(
                ExclusionRecord(
                    rel, idx + 1, tool, "path-exclusion", [], target, reason
                )
                for target in targets
            )
    return records


def _toml_section_tool(section: str, default_tool: str) -> str | None:
    if default_tool != "pyproject":
        return default_tool
    parts = section.split(".")
    if len(parts) >= 2 and parts[0] == "tool":
        name = parts[1]
        if name in ("ruff", "mypy", "pylint", "bandit", "pyright", "typos"):
            return name
    return None


def _toml_key_kind(tool: str, section: str, key: str) -> str | None:
    low = key.lower()
    if (
        tool == "gitleaks"
        and "allowlist" in section.lower()
        and low in ("paths", "regexes", "stopwords", "commits")
    ):
        return "allowlist"
    if low in ("ignore", "extend-ignore", "disable", "disable_error_code", "skips"):
        return "rule-disable"
    if low in ("per-file-ignores", "extend-per-file-ignores"):
        return "per-file-ignore"
    if low in ("exclude", "extend-exclude", "exclude_dirs", "ignore-paths"):
        return "path-exclusion"
    if tool == "typos" and low in ("extend-ignore-re", "extend-ignore-identifiers-re"):
        return "allowlist"
    if tool == "pyright" and low.startswith("report"):
        return "rule-disable"
    return None


def _toml_item_records(
    site: _LineSite, kind: str, items: list[str]
) -> list[ExclusionRecord]:
    if kind == "rule-disable":
        return [
            ExclusionRecord(
                site.rel, site.line_no, site.tool, kind, [item], None, site.reason
            )
            for item in items
        ]
    return [
        ExclusionRecord(site.rel, site.line_no, site.tool, kind, [], item, site.reason)
        for item in items
    ]


def _scan_toml_kv(
    target: _ScanTarget,
    idx: int,
    section: str,
    code: str,
) -> tuple[list[ExclusionRecord], tuple[str, str, str | None] | None]:
    kv_match = re.match(r"^([A-Za-z0-9_.-]+)\s*=\s*(.+)$", code)
    if not kv_match:
        return [], None
    key, val = kv_match.group(1), kv_match.group(2).strip()
    kind = _toml_key_kind(target.tool, section, key)
    if kind is None:
        return [], None
    reason = _reason_at(target.lines, idx, "hash")
    site = _LineSite(target.rel, idx + 1, target.tool, reason)
    if target.tool == "pyright" and key.startswith("report"):
        if val in ('"none"', "'none'", "false"):
            return [
                ExclusionRecord(
                    site.rel,
                    site.line_no,
                    site.tool,
                    "rule-disable",
                    [key],
                    None,
                    reason,
                )
            ], None
        return [], None
    items = _extract_quoted_items(val)
    if val.startswith("[") and "]" not in val:
        return _toml_item_records(site, kind, items), (kind, target.tool, reason)
    if kind == "rule-disable" and items:
        return [
            ExclusionRecord(
                site.rel, site.line_no, site.tool, kind, items, None, reason
            )
        ], None
    return (
        [
            ExclusionRecord(site.rel, site.line_no, site.tool, kind, [], item, reason)
            for item in items
        ],
        None,
    )


def _scan_toml(rel: str, default_tool: str, lines: list[str]) -> list[ExclusionRecord]:
    records: list[ExclusionRecord] = []
    section = ""
    multiline: tuple[str, str, str | None] | None = None

    for idx, raw in enumerate(lines):
        code = _strip_hash_comment(raw).strip()
        if not code:
            continue
        sec_match = re.match(r"^\[\[?([^\]]+)\]\]?$", code)
        if sec_match:
            section = sec_match.group(1).strip()
            multiline = None
            continue
        tool = _toml_section_tool(section, default_tool)
        if tool is None:
            continue

        if multiline is not None:
            ml_kind, ml_tool, ml_reason = multiline
            if code.startswith("]"):
                multiline = None
                continue
            reason = _reason_at(lines, idx, "hash") or ml_reason
            site = _LineSite(rel, idx + 1, ml_tool, reason)
            records.extend(
                _toml_item_records(site, ml_kind, _extract_quoted_items(code))
            )
            if "]" in code:
                multiline = None
            continue

        if section.endswith(("per-file-ignores", "extend-per-file-ignores")):
            pf_match = re.match(r'^["\']([^"\']+)["\']\s*=\s*(.+)$', code)
            if pf_match:
                records.append(
                    ExclusionRecord(
                        rel,
                        idx + 1,
                        tool,
                        "per-file-ignore",
                        _extract_quoted_items(pf_match.group(2)),
                        pf_match.group(1),
                        _reason_at(lines, idx, "hash"),
                    )
                )
            continue

        added, next_ml = _scan_toml_kv(
            _ScanTarget(rel, tool, lines), idx, section, code
        )
        records.extend(added)
        if next_ml is not None:
            multiline = next_ml
    return records


def _inline_yaml_list(val: str) -> list[str]:
    return [v.strip().strip("\"'") for v in val.strip("[]").split(",") if v.strip()]


def _scan_yaml_list_item(
    site: _LineSite,
    item: str,
    list_ctx: tuple[int, str, str | None, str | None],
) -> ExclusionRecord:
    _, kind, rule_name, hdr_reason = list_ctx
    reason = site.reason or hdr_reason
    if kind == "rule-disable":
        return ExclusionRecord(
            site.rel, site.line_no, site.tool, kind, [item], None, reason
        )
    if kind == "per-file-ignore":
        return ExclusionRecord(
            site.rel,
            site.line_no,
            site.tool,
            kind,
            [rule_name] if rule_name else [],
            item,
            reason,
        )
    return ExclusionRecord(site.rel, site.line_no, site.tool, kind, [], item, reason)


def _scan_yaml_zizmor(
    kv: _YamlKv,
) -> tuple[list[ExclusionRecord], tuple[int, str, str | None, str | None] | None]:
    if len(kv.parent_keys) < 2 or kv.parent_keys[-2] != "rules":
        return [], None
    rule = kv.parent_keys[-1]
    site = kv.site
    if kv.key == "disable" and kv.val.lower() == "true":
        return [
            ExclusionRecord(
                site.rel,
                site.line_no,
                "zizmor",
                "rule-disable",
                [rule],
                None,
                site.reason,
            )
        ], None
    if kv.key == "ignore":
        if kv.val.startswith("["):
            return [
                ExclusionRecord(
                    site.rel,
                    site.line_no,
                    "zizmor",
                    "per-file-ignore",
                    [rule],
                    item,
                    site.reason,
                )
                for item in _inline_yaml_list(kv.val)
            ], None
        if not kv.val:
            return [], (kv.indent, "per-file-ignore", rule, site.reason)
    return [], None


def _scan_yaml_kv(
    kv: _YamlKv,
) -> tuple[list[ExclusionRecord], tuple[int, str, str | None, str | None] | None]:
    site = kv.site
    if site.tool == "zizmor":
        return _scan_yaml_zizmor(kv)
    if site.tool == "markdownlint":
        if kv.key == "ignores" and kv.val.startswith("["):
            return [
                ExclusionRecord(
                    site.rel,
                    site.line_no,
                    site.tool,
                    "path-exclusion",
                    [],
                    item,
                    site.reason,
                )
                for item in _inline_yaml_list(kv.val)
            ], None
        if kv.key == "ignores" and not kv.val:
            return [], (kv.indent, "path-exclusion", None, site.reason)
        if kv.val.lower() == "false" and (
            re.match(r"^MD\d{3}$", kv.key) or "config" in kv.parent_keys
        ):
            return [
                ExclusionRecord(
                    site.rel,
                    site.line_no,
                    site.tool,
                    "rule-disable",
                    [kv.key],
                    None,
                    site.reason,
                )
            ], None
        return [], None
    if site.tool == "rubocop":
        if kv.key == "Enabled" and kv.val.lower() == "false" and kv.parent_keys:
            return [
                ExclusionRecord(
                    site.rel,
                    site.line_no,
                    site.tool,
                    "rule-disable",
                    [kv.parent_keys[-1]],
                    None,
                    site.reason,
                )
            ], None
        if kv.key == "Exclude" and not kv.val:
            return [], (kv.indent, "path-exclusion", None, site.reason)
        return [], None
    if kv.key in ("disable", "skip-check") and not kv.val:
        return [], (kv.indent, "rule-disable", None, site.reason)
    if (
        kv.key
        in (
            "exclude-dirs",
            "exclude-files",
            "skip-path",
            "skip-dirs",
            "skip-files",
            "ignorePatterns",
        )
        and not kv.val
    ):
        return [], (kv.indent, "path-exclusion", None, site.reason)
    return [], None


def _scan_yaml(rel: str, tool: str, lines: list[str]) -> list[ExclusionRecord]:
    records: list[ExclusionRecord] = []
    stack: list[tuple[int, str]] = []
    list_ctx: tuple[int, str, str | None, str | None] | None = None

    for idx, raw in enumerate(lines):
        code = _strip_hash_comment(raw).rstrip()
        stripped = code.lstrip()
        if not stripped or stripped == "---":
            continue
        indent = len(code) - len(stripped)

        if (
            list_ctx is not None
            and indent <= list_ctx[0]
            and not stripped.startswith("-")
        ):
            list_ctx = None

        if stripped.startswith("- "):
            item = stripped[2:].strip().strip("\"'")
            if list_ctx is not None and item:
                site = _LineSite(rel, idx + 1, tool, _reason_at(lines, idx, "hash"))
                records.append(_scan_yaml_list_item(site, item, list_ctx))
            continue

        while stack and stack[-1][0] >= indent:
            stack.pop()
        kv = re.match(r'^["\']?([A-Za-z0-9_./@-]+)["\']?\s*:\s*(.*)$', stripped)
        if not kv:
            continue
        key, val = kv.group(1), kv.group(2).strip()
        parent_keys = [k for _, k in stack]
        stack.append((indent, key))
        site = _LineSite(rel, idx + 1, tool, _reason_at(lines, idx, "hash"))
        added, next_ctx = _scan_yaml_kv(_YamlKv(site, indent, key, val, parent_keys))
        records.extend(added)
        if next_ctx is not None:
            list_ctx = next_ctx
    return records


def _load_jsonc_parser() -> Any:
    script_dir = os.path.dirname(os.path.abspath(__file__))
    loader = importlib.machinery.SourceFileLoader(
        "jsonc_parser", os.path.join(script_dir, "jsonc_parser.py")
    )
    spec = importlib.util.spec_from_loader(loader.name, loader)
    if spec is None:
        raise RuntimeError("failed to load jsonc_parser spec")
    module = importlib.util.module_from_spec(spec)
    loader.exec_module(module)
    return module


_JSONC = _load_jsonc_parser()


def _jsonc_scalar_off_token(node: tuple[str, Any, int]) -> str | None:
    kind, val, _ = node
    if kind == "string" and val in ("off", "none"):
        return f'"{val}"'
    if kind == "bool" and val is False:
        return "false"
    if kind == "number" and val == 0:
        return "0"
    return None


def _jsonc_off_record(
    site: _LineSite, rule_id: str, val: str
) -> ExclusionRecord | None:
    is_md = (
        site.tool == "markdownlint"
        and (re.match(r"^MD\d{3}$", rule_id) or val == "false")
        and rule_id not in ("default", "noInlineConfig", "gitignore")
    )
    is_other = (
        (site.tool == "biome" and val == '"off"')
        or (site.tool == "eslint" and val in ('"off"', "0"))
        or (site.tool == "pyright" and rule_id.startswith("report"))
    )
    if is_md or is_other:
        return ExclusionRecord(
            site.rel,
            site.line_no,
            site.tool,
            "rule-disable",
            [rule_id],
            None,
            site.reason,
        )
    return None


def _jsonc_rule_disable(
    site: _LineSite, key: str, val_node: tuple[str, Any, int]
) -> ExclusionRecord | None:
    off_val = _jsonc_scalar_off_token(val_node)
    if off_val is not None:
        return _jsonc_off_record(site, key, off_val)
    if (
        site.tool == "eslint"
        and val_node[0] == "array"
        and val_node[1]
        and _jsonc_scalar_off_token(val_node[1][0]) in ('"off"', "0")
    ):
        return ExclusionRecord(
            site.rel, site.line_no, site.tool, "rule-disable", [key], None, site.reason
        )
    if site.tool == "biome" and val_node[0] == "object" and key != "level":
        level_off = any(
            ck == "level" and _jsonc_scalar_off_token(cv) == '"off"'
            for ck, _, cv in val_node[1]
        )
        if level_off:
            return ExclusionRecord(
                site.rel,
                site.line_no,
                site.tool,
                "rule-disable",
                [key],
                None,
                site.reason,
            )
    return None


def _walk_jsonc_paths(
    ctx: _JsoncWalk, key: str, val_node: tuple[str, Any, int], reason: str | None
) -> None:
    if key == "includes" and ctx.tool != "biome":
        _walk_jsonc(ctx, val_node)
        return
    mode = "biome-includes" if key == "includes" else "path-exclusion"
    for elem_kind, elem_val, elem_line in val_node[1]:
        if elem_kind != "string":
            _walk_jsonc(ctx, (elem_kind, elem_val, elem_line))
            continue
        if mode == "biome-includes" and not elem_val.startswith("!"):
            continue
        target = elem_val.lstrip("!") if mode == "biome-includes" else elem_val
        elem_reason = _reason_at(ctx.lines, elem_line - 1, "slash") or reason
        ctx.records.append(
            ExclusionRecord(
                ctx.rel, elem_line, ctx.tool, "path-exclusion", [], target, elem_reason
            )
        )


def _walk_jsonc(ctx: _JsoncWalk, node: tuple[str, Any, int]) -> None:
    kind, val, _ = node
    if kind == "array":
        for elem in val:
            _walk_jsonc(ctx, elem)
        return
    if kind != "object":
        return

    for key, key_line, val_node in val:
        reason = _reason_at(ctx.lines, key_line - 1, "slash")
        site = _LineSite(ctx.rel, key_line, ctx.tool, reason)
        rec = _jsonc_rule_disable(site, key, val_node)
        if rec is not None:
            ctx.records.append(rec)
            continue
        if (
            key in ("ignores", "ignore", "exclude", "ignorePatterns", "includes")
            and val_node[0] == "array"
        ):
            _walk_jsonc_paths(ctx, key, val_node, reason)
            continue
        _walk_jsonc(ctx, val_node)


def _scan_jsonc(
    rel: str, tool: str, text: str, lines: list[str]
) -> tuple[list[ExclusionRecord], dict[str, str] | None]:
    try:
        root = _JSONC.parse_jsonc(text)
    except _JSONC.JsoncParseError as exc:
        return [], {"code": "unparsable-config", "surface": rel, "detail": str(exc)}
    if root is None:
        return [], None
    records: list[ExclusionRecord] = []
    _walk_jsonc(_JsoncWalk(rel, tool, lines, records), root)
    return records, None


def _discover_config_files(root: Path) -> list[str]:
    git_bin = shutil.which("git")
    if git_bin:
        try:
            done = subprocess.run(  # noqa: S603
                [
                    git_bin,
                    "-C",
                    str(root),
                    "ls-files",
                    "-z",
                    "--cached",
                    "--others",
                    "--exclude-standard",
                ],
                capture_output=True,
                check=False,
            )
            if done.returncode == 0:
                raw_paths = [
                    p
                    for p in done.stdout.decode("utf-8", "surrogateescape").split("\0")
                    if p
                ]
                return sorted(
                    p for p in raw_paths if os.path.basename(p) in CONFIG_TOOL_BY_NAME
                )
        except OSError:
            pass

    found: list[str] = []
    for dirpath, dirs, names in os.walk(root):
        dirs[:] = sorted(d for d in dirs if d not in PRUNE_DIRS)
        for name in sorted(names):
            if name in CONFIG_TOOL_BY_NAME:
                rel = os.path.relpath(os.path.join(dirpath, name), root).replace(
                    os.sep, "/"
                )
                found.append(rel)
    return sorted(found)


def scan_repo_configs(
    root: Path,
) -> tuple[list[str], list[ExclusionRecord], list[dict[str, str]]]:
    config_files = _discover_config_files(root)
    records: list[ExclusionRecord] = []
    gaps: list[dict[str, str]] = []
    for rel in config_files:
        name = os.path.basename(rel)
        tool, fmt = CONFIG_TOOL_BY_NAME[name]
        full = root / rel
        if not full.is_file():
            continue
        try:
            text = full.read_text(encoding="utf-8", errors="replace")
        except OSError as exc:
            gaps.append(
                {"code": "unreadable-config", "surface": rel, "detail": str(exc)}
            )
            continue
        lines = text.splitlines()
        if fmt == "rc":
            records.extend(_scan_rc(rel, tool, lines))
        elif fmt == "ignore":
            records.extend(_scan_ignore_file(rel, tool, lines))
        elif fmt == "ini":
            records.extend(_scan_ini(rel, tool, lines))
        elif fmt == "toml":
            records.extend(_scan_toml(rel, tool, lines))
        elif fmt == "yaml":
            records.extend(_scan_yaml(rel, tool, lines))
        elif fmt == "jsonc":
            jsonc_records, jsonc_gap = _scan_jsonc(rel, tool, text, lines)
            records.extend(jsonc_records)
            if jsonc_gap is not None:
                gaps.append(jsonc_gap)
    records.sort(
        key=lambda r: (
            r.file,
            r.line,
            r.tool,
            r.kind,
            ",".join(r.rules),
            r.target or "",
        )
    )
    return config_files, records, gaps


def resolve_repo_identity(root: Path) -> str:
    git_bin = shutil.which("git")
    if git_bin:
        try:
            done = subprocess.run(  # noqa: S603
                [git_bin, "-C", str(root), "remote", "get-url", "origin"],
                capture_output=True,
                text=True,
                check=False,
            )
            if done.returncode == 0:
                url = done.stdout.strip()
                match = re.search(r"[:/]([^/:]+/[^/]+?)(?:\.git)?$", url)
                if match:
                    return match.group(1)
        except OSError:
            pass
    return str(root.resolve())


def to_candidate_handoff(
    root: Path,
    records: list[ExclusionRecord],
    gaps: list[dict[str, str]],
    elapsed_ms: int,
) -> dict[str, Any]:
    candidates: list[dict[str, Any]] = []
    for rec in records:
        if rec.justified:
            continue
        rule_part = ",".join(rec.rules) if rec.rules else (rec.target or "entry")
        candidates.append(
            {
                "id": f"config-exclusion:{rec.tool}:{rec.file}:{rec.line}:{rec.kind}:{rule_part}",
                "dimension": "config-exclusion",
                "summary": f"Unjustified {rec.tool} {rec.kind} ({rule_part}) in {rec.file}:{rec.line}",
                "locations": [{"path": rec.file, "line": rec.line}],
                "evidence": f"{rec.tool} {rec.kind} for {rule_part} has no adjacent comment explaining why it is suppressed.",
                "rung": 3,
                "confidence": "medium-low",
                "metrics": rec.to_dict(),
                "size_hint": "S",
                "human_gated": True,
            }
        )
    status = "ok" if not gaps else ("partial" if candidates else "gap")
    return {
        "schema_version": "candidate-handoff/v1",
        "producer": {
            "plugin": "code-metrics",
            "skill": "audit-suppressions",
            "script": "skills/audit-suppressions/scripts/config-exclusion-scan.py",
        },
        "repo": resolve_repo_identity(root),
        "status": status,
        "elapsed_ms": max(0, elapsed_ms),
        "candidates": candidates,
        "gaps": gaps,
    }


def parse_args(argv: list[str]) -> dict[str, Any]:
    opts: dict[str, Any] = {
        "repo": ".",
        "json": False,
        "unattended": False,
        "help": False,
    }
    i = 0
    while i < len(argv):
        arg = argv[i]
        if arg in ("-h", "--help"):
            opts["help"] = True
        elif arg == "--json":
            opts["json"] = True
        elif arg == "--unattended":
            opts["unattended"] = True
        elif arg == "--repo":
            if i + 1 >= len(argv) or not argv[i + 1]:
                raise UsageError("--repo needs a directory path")
            i += 1
            opts["repo"] = argv[i]
        elif arg.startswith("--repo="):
            val = arg.split("=", 1)[1]
            if not val:
                raise UsageError("--repo needs a directory path")
            opts["repo"] = val
        else:
            raise UsageError(f"unknown option: {arg}")
        i += 1
    return opts


def main(argv: list[str]) -> int:
    start = time.monotonic()
    try:
        opts = parse_args(argv)
        if opts["help"]:
            print((__doc__ or "").strip())
            return 0
        root = Path(opts["repo"]).resolve()
        if not root.is_dir():
            raise UsageError(f"--repo directory does not exist: {opts['repo']}")
        config_files, records, gaps = scan_repo_configs(root)
    except UsageError as exc:
        print(f"config-exclusion-scan.py: {exc}", file=sys.stderr)
        return 2

    elapsed_ms = int((time.monotonic() - start) * 1000)
    if opts["unattended"] and opts["json"]:
        print(
            json.dumps(to_candidate_handoff(root, records, gaps, elapsed_ms), indent=2)
        )
        return 0

    payload = {
        "repo": resolve_repo_identity(root),
        "config_files": config_files,
        "counts": {
            "exclusions": len(records),
            "unjustified": sum(1 for r in records if not r.justified),
        },
        "exclusions": [r.to_dict() for r in records],
        "gaps": gaps,
    }
    print(json.dumps(payload, indent=2))
    return 0


if __name__ == "__main__":
    if sys.version_info < MIN_PYTHON:
        print(
            "config-exclusion-scan.py needs Python %d.%d or later" % MIN_PYTHON,
            file=sys.stderr,
        )
        sys.exit(2)
    sys.exit(main(sys.argv[1:]))
