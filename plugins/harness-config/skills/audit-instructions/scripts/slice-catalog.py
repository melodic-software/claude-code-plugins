#!/usr/bin/env python3
"""Slice audit-instructions reference/criteria.md to only the check rows a lane or verifier can fire.

Usage:
  slice-catalog.py --catalog <criteria.md> [--surface <path>]... [--surfaces-from <file>]
                   [--target-model <ver>] [--opinion] [--checks <I6,I8,...>] [--json-stats]

Read-only: prints the sliced markdown catalog to stdout (or JSON token/byte stats with --json-stats).
Exit 0 on success, 2 on usage error.
"""

from __future__ import annotations

import json
import re
import sys
from dataclasses import dataclass
from pathlib import Path
from typing import Any

MEMORY_BASENAMES = frozenset({"CLAUDE.md", "CLAUDE.local.md", "AGENTS.md"})
NON_MEMORY_ONLY_CHECKS = frozenset({"I1", "I2", "I3", "I4", "I5", "I13"})
AGENT_ONLY_CHECKS = frozenset({"I40", "I41", "I42"})
SKILL_ONLY_CHECKS = frozenset({"I31", "I32", "I33"})
SKILL_OR_AGENT_CHECKS = frozenset({"I14", "I29", "I34"})
MEMORY_ONLY_CHECKS = frozenset({"I43"})
PAIRWISE_ONLY_CHECKS = frozenset({"I15"})

CHECK_HEADING_RE = re.compile(r"^###\s+(I\d+)\s*:\s*(.*)$")
H2_HEADING_RE = re.compile(r"^##\s+")
MODEL_TOKEN_RE = re.compile(r"`((?:opus|sonnet|haiku|fable)-[0-9][0-9.-]*)`")


@dataclass(frozen=True)
class CheckSection:
    check_id: str
    heading: str
    body: str
    is_opinion: bool
    model_scope: frozenset[str]


class UsageError(Exception):
    pass


def classify_surface(path: str) -> str:
    norm = path.replace("\\", "/")
    base = norm.rsplit("/", 1)[-1]
    parts = [p for p in norm.split("/") if p]
    if base in MEMORY_BASENAMES:
        return "memory"
    if ".claude" in parts and "rules" in parts:
        return "memory"
    if (
        "rules" in parts
        and norm.endswith(".md")
        and "skills" not in parts
        and "agents" not in parts
    ):
        return "memory"
    if "agents" in parts and norm.endswith(".md"):
        return "agent"
    if base == "SKILL.md" or "skills" in parts:
        return "skill"
    if "hooks" in parts or base == "hooks.json":
        return "hook"
    return "other"


def _trim_separator_end(lines: list[str], end_idx: int) -> int:
    idx = end_idx
    while idx > 0 and not lines[idx - 1].strip():
        idx -= 1
    if idx > 0 and lines[idx - 1].strip() == "---":
        idx -= 1
    return idx


def parse_catalog(text: str) -> tuple[str, list[CheckSection], str]:
    lines = text.splitlines(keepends=True)
    sections: list[CheckSection] = []
    starts: list[tuple[int, str, str]] = []

    for idx, line in enumerate(lines):
        match = CHECK_HEADING_RE.match(line.rstrip("\r\n"))
        if match:
            starts.append((idx, match.group(1), line.rstrip("\r\n")))

    if not starts:
        return text, [], ""

    preamble = "".join(lines[: starts[0][0]])
    trailing_start = len(lines)

    for pos, (start_idx, check_id, heading) in enumerate(starts):
        upper = starts[pos + 1][0] if pos + 1 < len(starts) else len(lines)
        end_idx = upper
        for k in range(start_idx + 1, upper):
            if H2_HEADING_RE.match(lines[k].rstrip("\r\n")):
                end_idx = _trim_separator_end(lines, k)
                if pos + 1 == len(starts):
                    trailing_start = k
                break
        body = "".join(lines[start_idx:end_idx])
        meta_block = "".join(lines[start_idx + 1 : min(start_idx + 8, end_idx)])
        is_opinion = "Authority `OPINION`" in meta_block
        model_scope: set[str] = set()
        if "Model scope:" in meta_block:
            scope_part = meta_block.split("Model scope:", 1)[1]
            scope_line = scope_part.split("\n\n", 1)[0]
            model_scope.update(MODEL_TOKEN_RE.findall(scope_line))
        sections.append(
            CheckSection(
                check_id=check_id,
                heading=heading,
                body=body,
                is_opinion=is_opinion,
                model_scope=frozenset(model_scope),
            )
        )

    trailing = "".join(lines[trailing_start:])
    return preamble, sections, trailing


def check_applies_to_classes(check_id: str, classes: set[str]) -> bool:
    if check_id in PAIRWISE_ONLY_CHECKS:
        return False
    has_memory = "memory" in classes
    has_non_memory = bool(classes - {"memory"})
    has_skill = "skill" in classes
    has_agent = "agent" in classes

    if check_id in NON_MEMORY_ONLY_CHECKS:
        return has_non_memory
    if check_id in MEMORY_ONLY_CHECKS:
        return has_memory
    if check_id in AGENT_ONLY_CHECKS:
        return has_agent
    if check_id in SKILL_ONLY_CHECKS:
        return has_skill
    if check_id in SKILL_OR_AGENT_CHECKS:
        return has_skill or has_agent
    return True


def select_sections(
    sections: list[CheckSection],
    surfaces: list[str],
    target_model: str | None,
    opinion: bool,
    explicit_checks: set[str] | None,
) -> list[CheckSection]:
    if explicit_checks is not None:
        return [s for s in sections if s.check_id in explicit_checks]

    classes = (
        {classify_surface(p) for p in surfaces}
        if surfaces
        else {"memory", "skill", "agent", "hook", "other"}
    )
    selected: list[CheckSection] = []
    for sec in sections:
        if sec.is_opinion and not opinion:
            continue
        if not check_applies_to_classes(sec.check_id, classes):
            continue
        if target_model and sec.model_scope and target_model not in sec.model_scope:
            continue
        selected.append(sec)
    return selected


def parse_args(argv: list[str]) -> dict[str, Any]:
    opts: dict[str, Any] = {
        "catalog": None,
        "surfaces": [],
        "surfaces_from": None,
        "target_model": None,
        "opinion": False,
        "checks": None,
        "json_stats": False,
        "bytes_per_token": 2.7,
        "help": False,
    }
    i = 0
    while i < len(argv):
        arg = argv[i]
        if arg in ("-h", "--help"):
            opts["help"] = True
        elif arg == "--opinion":
            opts["opinion"] = True
        elif arg == "--json-stats":
            opts["json_stats"] = True
        elif arg in (
            "--catalog",
            "--surface",
            "--surfaces-from",
            "--target-model",
            "--checks",
            "--bytes-per-token",
        ):
            if i + 1 >= len(argv) or not argv[i + 1]:
                raise UsageError(f"{arg} requires a value")
            val = argv[i + 1]
            i += 1
            if arg == "--surface":
                opts["surfaces"].append(val)
            elif arg == "--checks":
                opts["checks"] = {
                    tok.strip().upper() for tok in val.split(",") if tok.strip()
                }
            elif arg == "--bytes-per-token":
                try:
                    bpt = float(val)
                except ValueError as exc:
                    raise UsageError(
                        f"--bytes-per-token must be a number: {val}"
                    ) from exc
                if bpt <= 0:
                    raise UsageError(f"--bytes-per-token must be positive: {val}")
                opts["bytes_per_token"] = bpt
            else:
                opts[arg.lstrip("-").replace("-", "_")] = val
        else:
            raise UsageError(f"unknown argument: {arg}")
        i += 1
    return opts


def main(argv: list[str]) -> int:
    try:
        opts = parse_args(argv)
        if opts["help"]:
            print((__doc__ or "").strip())
            return 0
        if not opts["catalog"]:
            raise UsageError("--catalog is required")
        catalog_path = Path(opts["catalog"])
        if not catalog_path.is_file():
            raise UsageError(f"catalog file not found: {catalog_path}")
        surfaces = list(opts["surfaces"])
        if opts["surfaces_from"]:
            sf = Path(opts["surfaces_from"])
            if not sf.is_file():
                raise UsageError(f"surfaces file not found: {sf}")
            surfaces.extend(
                line.strip()
                for line in sf.read_text(encoding="utf-8").splitlines()
                if line.strip()
            )

        raw = catalog_path.read_text(encoding="utf-8")
        preamble, sections, trailing = parse_catalog(raw)
        selected = select_sections(
            sections,
            surfaces=surfaces,
            target_model=opts["target_model"],
            opinion=opts["opinion"],
            explicit_checks=opts["checks"],
        )
    except UsageError as exc:
        print(f"slice-catalog.py: {exc}", file=sys.stderr)
        return 2

    header = (
        f"# Sliced audit-instructions catalog ({len(selected)} of {len(sections)} checks)\n\n"
        f"Checks included: {', '.join(s.check_id for s in selected) or 'none'}\n\n"
    )
    parts = [header]
    if preamble.strip():
        parts.append(preamble.rstrip() + "\n\n")
    parts.append("".join(s.body for s in selected))
    if trailing.strip():
        parts.append("\n---\n\n" + trailing.lstrip("\n"))
    rendered = "".join(parts)
    if opts["json_stats"]:
        full_bytes = len(raw.encode("utf-8"))
        sliced_bytes = len(rendered.encode("utf-8"))
        bpt = opts["bytes_per_token"]
        print(
            json.dumps(
                {
                    "total_checks": len(sections),
                    "included_checks": [s.check_id for s in selected],
                    "excluded_checks": [
                        s.check_id for s in sections if s not in selected
                    ],
                    "full_bytes": full_bytes,
                    "sliced_bytes": sliced_bytes,
                    "full_tokens": round(full_bytes / bpt),
                    "sliced_tokens": round(sliced_bytes / bpt),
                    "reduction_ratio": round(1 - (sliced_bytes / full_bytes), 4)
                    if full_bytes
                    else 0.0,
                },
                indent=2,
            )
        )
        return 0

    sys.stdout.write(rendered)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
