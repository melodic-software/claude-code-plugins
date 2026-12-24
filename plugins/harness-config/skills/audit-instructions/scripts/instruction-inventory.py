#!/usr/bin/env python3
"""Read-only Stage 1 inventory of agent instruction files and existing deterministic checks.

Usage:
  instruction-inventory.py [--repo <dir>] [--json] [--unattended] [--promote]
                           [--inventory-out <file>] [--raw-inventory] [--help]

Discovers git-tracked and unignored instruction files (AGENTS.md, CLAUDE.md, GEMINI.md,
.claude/rules/**, and consumer-declared instruction files) and existing deterministic checks
(ecosystem records, linter/formatter/static-analysis configs, git hooks, CI workflows, and
harness hooks) without walking gitignored directories.

Under --json (and --json --unattended), prints a candidate-handoff/v1 envelope on stdout:
- Default mode: candidates is [] with gaps[] for any unresolved prerequisite/ecosystem.
- --promote mode: emits strict zero-judgment deterministic-promotion candidates ranked per
  docs/contracts/enforcement-ladder/README.md and lib/references/check-placement.md,
  each paired with the prose lines to delete once deterministic enforcement lands.

Exit 0 on success (including fail-open gaps); 2 on usage error or unreadable --repo.
"""

from __future__ import annotations

import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import time
from pathlib import Path
from typing import Any, cast
from urllib.parse import urlsplit, urlunsplit

MIN_PYTHON = (3, 11)
PRUNE_DIRS = frozenset(
    {".git", "node_modules", ".venv", "venv", "target", "dist", "build", "__pycache__"}
)
INSTRUCTION_BASENAMES = frozenset({"AGENTS.md", "CLAUDE.md", "GEMINI.md"})

GIT_HOOK_MARKERS = frozenset(
    {
        "lefthook.yml",
        "lefthook.yaml",
        ".lefthook.yml",
        ".pre-commit-config.yaml",
        ".husky",
        ".githooks",
    }
)
CI_CONFIG_FILES = frozenset({".gitlab-ci.yml", "azure-pipelines.yml", "Jenkinsfile"})
CONFIG_FILE_PATTERNS = re.compile(
    r"^(?:\.editorconfig|\.[a-z0-9_-]*lint[a-z0-9._-]*|\.[a-z0-9_-]*fmt[a-z0-9._-]*|"
    r"\.[a-z0-9_-]*format[a-z0-9._-]*|\.[a-z0-9_-]*check[a-z0-9._-]*|"
    r"[a-z0-9_-]*(?:lint|format|fmt|typos|check|analyzer|config)\.(?:json|jsonc|toml|ya?ml|ini|cfg|rc)|"
    r"pyproject\.toml|biome\.jsonc?|ruff\.toml|\.shellcheckrc|\.flake8|mypy\.ini|"
    r"\.pylintrc|pyrightconfig\.json|tsconfig\.json|zizmor\.ya?ml)$",
    re.IGNORECASE,
)

SOURCE_EXTENSIONS = frozenset(
    {
        ".py",
        ".js",
        ".jsx",
        ".ts",
        ".tsx",
        ".mjs",
        ".cjs",
        ".go",
        ".rs",
        ".cs",
        ".java",
        ".rb",
        ".sh",
        ".bash",
        ".ps1",
        ".kt",
        ".swift",
        ".c",
        ".cpp",
        ".h",
        ".hpp",
    }
)

JUDGMENT_SIGNALS = re.compile(
    r"\b(?:cohesi(?:ve|veness|on)|abstractions?|clean\s+architecture|clear\s+(?:names?|naming)|"
    r"readab(?:le|ility)|idiomatic(?:ally)?|maintainab\w*|premature\s+generalizations?|"
    r"good\s+design|prefer\s+simplicity|thoughtful(?:ly|ness)?|judg(?:e)?ments?|"
    r"weigh(?:s|ed|ing)?|trade-?offs?|sensib(?:le|ly)|appropriate(?:ly|ness)?|"
    r"well-?structured|modular\w*|elegan(?:t|tly|ce))\b",
    re.IGNORECASE,
)
PRE_EXEC_TOOL_BLOCK = re.compile(
    r"\b(?:never|do\s+not|don't|must\s+not|forbid|block)\b[^\n]{0,120}"
    r"(?:rm\s+-rf|force[- ]push|git\s+push\s+--force|drop\s+table|sudo\b|"
    r"curl\s+[^\n]*\|\s*sh|without\s+(?:explicit\s+)?confirmation|"
    r"before\s+(?:running|executing)\s+(?:a\s+)?(?:destructive|dangerous))",
    re.IGNORECASE,
)
MECHANICAL_LINT_FORMAT_RULE = re.compile(
    r"\b(?:always|never|must|do\s+not|don't|use|indent|enforce|require)\b[^\n]{0,120}"
    r"(?:\b(?:kebab-case|snake_case|camelCase|PascalCase|tabs?|spaces?|\d+[- ]space|"
    r"trailing\s+(?:whitespace|commas?|newlines?)|semicolons?|single\s+quotes?|double\s+quotes?|"
    r"line\s+length|max[- ]line|lf\s+line\s+endings?|crlf|unused\s+imports?|"
    r"sort(?:ed)?\s+imports?|file\s+names?\s+must|filenames?\s+must|no\s+console\.log|"
    r"conventional\s+commits?)\b)",
    re.IGNORECASE,
)
COMMIT_MSG_RULE = re.compile(
    r"\b(?:commit\s+messages?|conventional\s+commits?)\b", re.IGNORECASE
)
FENCE_RE = re.compile(r"(`{3,}(?!.*`)|~{3,})(.*)")


class UsageError(Exception):
    pass


def _list_repo_files(root: Path) -> tuple[list[str], bool]:
    git_bin = shutil.which("git")
    if not git_bin:
        return [], False
    try:
        done = subprocess.run(  # noqa: S603  # false-positive: an argument list, no shell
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
            files = [
                p
                for p in done.stdout.decode("utf-8", "surrogateescape").split("\0")
                if p
            ]
            return sorted(set(files)), True
    except OSError:
        pass

    found: list[str] = []
    for dirpath, dirs, names in os.walk(root):
        dirs[:] = sorted(d for d in dirs if d not in PRUNE_DIRS)
        base_dir = Path(dirpath)
        for name in sorted(names):
            rel = (base_dir / name).relative_to(root).as_posix()
            found.append(rel)
    return sorted(found), False


def _read_consumer_declared_instructions(root: Path, files: list[str]) -> set[str]:
    declared: set[str] = set()
    for rel in files:
        if not (
            rel.startswith(("config/", "docs/conventions/"))
            and rel.endswith((".yaml", ".yml"))
        ):
            continue
        full = root / rel
        if not full.is_file():
            continue
        try:
            text = full.read_text(encoding="utf-8", errors="replace")
        except OSError:
            continue
        in_block = False
        for line in text.splitlines():
            stripped = line.strip()
            if re.match(r"^instruction_files\s*:", stripped):
                in_block = True
                continue
            if in_block:
                if stripped.startswith("- "):
                    candidate = stripped[2:].strip().strip("\"'")
                    if (
                        candidate
                        and not candidate.startswith("/")
                        and ".." not in candidate.split("/")
                    ):
                        declared.add(candidate)
                elif stripped and not stripped.startswith("#"):
                    in_block = False
    return declared


def _classify_instruction_file(rel: str, declared: set[str]) -> str | None:
    base = rel.rsplit("/", 1)[-1]
    if base in INSTRUCTION_BASENAMES:
        return base.removesuffix(".md").lower()
    if rel.startswith(".claude/rules/") or "/.claude/rules/" in rel:
        return "claude-rule"
    if rel in declared:
        return "consumer-declared"
    return None


def _discover_checks(files: list[str]) -> dict[str, list[str]]:
    checks: dict[str, list[str]] = {
        "ecosystem_records": [],
        "linter_formatter_configs": [],
        "git_hooks": [],
        "ci_workflows": [],
        "harness_hooks": [],
    }
    for rel in files:
        base = rel.rsplit("/", 1)[-1]
        parts = rel.split("/")
        if rel.startswith("docs/conventions/ecosystems/") and rel.endswith(
            (".yaml", ".yml")
        ):
            checks["ecosystem_records"].append(rel)
        if base in GIT_HOOK_MARKERS or ".husky" in parts or ".githooks" in parts:
            checks["git_hooks"].append(rel)
        if (
            (rel.startswith(".github/workflows/") and rel.endswith((".yml", ".yaml")))
            or base in CI_CONFIG_FILES
            or rel.startswith(".circleci/")
        ):
            checks["ci_workflows"].append(rel)
        if rel in (
            ".claude/settings.json",
            ".claude/settings.local.json",
        ) or rel.endswith("hooks/hooks.json"):
            checks["harness_hooks"].append(rel)
        if CONFIG_FILE_PATTERNS.match(base):
            checks["linter_formatter_configs"].append(rel)
    for key in checks:
        checks[key] = sorted(set(checks[key]))
    return checks


def _as_object_dict(value: object) -> dict[object, object] | None:
    if not isinstance(value, dict):
        return None
    return cast(dict[object, object], value)


def _read_automation_ecosystem_records(root: Path) -> list[str]:
    auto_path = root / "automation.json"
    if not auto_path.is_file():
        return []
    try:
        raw: object = json.loads(auto_path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError):
        return []
    top = _as_object_dict(raw)
    conventions = _as_object_dict(top.get("conventions")) if top is not None else None
    ecosystems = (
        _as_object_dict(conventions.get("ecosystems"))
        if conventions is not None
        else None
    )
    if ecosystems is None:
        return []
    keys = sorted(k for k in ecosystems if isinstance(k, str))
    return [f"automation.json#conventions.ecosystems.{k}" for k in keys]


def _build_inventory(root: Path) -> dict[str, Any]:
    files, is_git = _list_repo_files(root)
    gaps: list[dict[str, str]] = []
    if not is_git:
        gaps.append(
            {
                "code": "not-a-repository",
                "surface": "git-discovery",
                "detail": f"{root} is not a git work tree; fell back to pruned directory walk.",
            }
        )

    declared = _read_consumer_declared_instructions(root, files)
    instruction_files: list[dict[str, str]] = []
    for rel in files:
        kind = _classify_instruction_file(rel, declared)
        if kind is not None and (root / rel).is_file():
            instruction_files.append({"path": rel, "kind": kind})

    checks = _discover_checks(files)
    auto_ecos = _read_automation_ecosystem_records(root)
    if auto_ecos:
        checks["ecosystem_records"] = sorted(
            set(checks["ecosystem_records"] + auto_ecos)
        )

    source_exts_set: set[str] = set()
    for rel in files:
        name = rel.rsplit("/", 1)[-1]
        if "." in name:
            ext = "." + name.rsplit(".", 1)[-1].lower()
            if ext in SOURCE_EXTENSIONS:
                source_exts_set.add(ext)
    source_exts = sorted(source_exts_set)
    if (
        source_exts
        and not checks["ecosystem_records"]
        and not checks["linter_formatter_configs"]
    ):
        gaps.append(
            {
                "code": "ecosystem-unresolved",
                "surface": "ecosystem-resolution",
                "detail": (
                    f"Source extensions ({', '.join(source_exts)}) found with no ecosystem record "
                    "under docs/conventions/ecosystems/ and no linter/formatter config."
                ),
            }
        )

    return {
        "is_git_repo": is_git,
        "instruction_files": instruction_files,
        "existing_checks": checks,
        "source_extensions": source_exts,
        "gaps": gaps,
    }


def _extract_promotion_candidates(
    root: Path, inv: dict[str, Any]
) -> list[dict[str, Any]]:
    candidates: list[dict[str, Any]] = []
    existing_check_counts = {k: len(v) for k, v in inv["existing_checks"].items()}
    for item in inv["instruction_files"]:
        rel = item["path"]
        try:
            lines = (
                (root / rel).read_text(encoding="utf-8", errors="replace").splitlines()
            )
        except OSError:
            continue

        fence = ""
        for lineno, raw in enumerate(lines, 1):
            stripped = raw.strip()
            if marker := FENCE_RE.match(stripped):
                run, rest = marker.groups()
                if not fence:
                    fence = run
                elif run.startswith(fence) and not rest:
                    fence = ""
                continue
            if fence or not stripped or stripped.startswith("#"):
                continue
            if JUDGMENT_SIGNALS.search(stripped):
                continue

            if PRE_EXEC_TOOL_BLOCK.search(stripped):
                target_rung = "harness-hook"
                rationale = (
                    "Pre-execution tool block cannot be intercepted by linters, git hooks, or CI; "
                    "promote to a harness PreToolUse action-guard and delete the prose rule."
                )
            elif COMMIT_MSG_RULE.search(
                stripped
            ) and MECHANICAL_LINT_FORMAT_RULE.search(stripped):
                target_rung = "git-hook-plus-ci"
                rationale = (
                    "Mechanical commit-message rule can be enforced deterministically by a commit-msg "
                    "git hook plus CI backstop; delete the prose rule once enforced."
                )
            elif MECHANICAL_LINT_FORMAT_RULE.search(stripped):
                target_rung = "linter-formatter-static-analysis"
                rationale = (
                    "Zero-judgment formatting/naming rule can be enforced deterministically by a "
                    "linter, formatter, or static-analysis rule (with git hook + CI backstop); "
                    "delete the prose rule once enforced."
                )
            else:
                continue

            digest = hashlib.sha256(f"{rel}:{lineno}:{stripped}".encode()).hexdigest()[
                :12
            ]
            candidates.append(
                {
                    "id": f"deterministic-promotion:{target_rung}:{rel}:{lineno}:{digest}",
                    "dimension": "deterministic-promotion",
                    "summary": f"Promote zero-judgment rule in {rel}:{lineno} to {target_rung} and delete prose",
                    "locations": [{"path": rel, "line": lineno}],
                    "evidence": f"{rationale} Line {lineno}: {stripped[:140]}",
                    "rung": 3,
                    "confidence": "medium-low",
                    "metrics": {
                        "target_rung": target_rung,
                        "prose_lines_to_delete": [lineno],
                        "zero_judgment": True,
                        "instruction_kind": item["kind"],
                        "existing_check_counts": existing_check_counts,
                    },
                    "size_hint": "S",
                    "human_gated": True,
                }
            )
    return candidates


def _strip_userinfo(url: str) -> str:
    if "://" in url:
        parts = urlsplit(url)
        host = re.sub(r":\d+$", "", parts.netloc.rsplit("@", 1)[-1])
        return urlunsplit((parts.scheme, host, parts.path, "", ""))
    if not url.startswith("/"):
        return re.sub(r"^[^/]+@", "", url)
    return url


def _repo_identity(root: Path) -> str:
    git_bin = shutil.which("git")
    if git_bin:
        try:
            done = subprocess.run(  # noqa: S603  # false-positive: an argument list, no shell
                [git_bin, "-C", str(root), "remote", "get-url", "origin"],
                capture_output=True,
                text=True,
                check=False,
            )
            if done.returncode == 0:
                clean = _strip_userinfo(done.stdout.strip())
                match = re.search(r"[:/]([^/:]+/[^/]+?)(?:\.git)?/?$", clean)
                if match and "@" not in match.group(1):
                    return match.group(1)
        except OSError:
            pass
    return str(root.resolve())


def parse_args(argv: list[str]) -> dict[str, Any]:
    opts: dict[str, Any] = {
        "repo": ".",
        "json": False,
        "unattended": False,
        "promote": False,
        "raw_inventory": False,
        "inventory_out": None,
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
        elif arg == "--promote":
            opts["promote"] = True
        elif arg == "--raw-inventory":
            opts["raw_inventory"] = True
        elif arg in ("--repo", "--inventory-out"):
            if i + 1 >= len(argv) or not argv[i + 1]:
                raise UsageError(f"{arg} requires a value")
            opts[arg.lstrip("-").replace("-", "_")] = argv[i + 1]
            i += 1
        elif arg.startswith("--repo="):
            val = arg.split("=", 1)[1]
            if not val:
                raise UsageError("--repo requires a value")
            opts["repo"] = val
        else:
            raise UsageError(f"unknown argument: {arg}")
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
        inv = _build_inventory(root)
    except UsageError as exc:
        print(f"instruction-inventory.py: {exc}", file=sys.stderr)
        return 2

    if opts["inventory_out"]:
        Path(opts["inventory_out"]).write_text(
            json.dumps(inv, indent=2) + "\n", encoding="utf-8"
        )

    if opts["raw_inventory"]:
        print(json.dumps(inv, indent=2))
        return 0

    candidates = _extract_promotion_candidates(root, inv) if opts["promote"] else []
    gaps = inv["gaps"]
    if not gaps:
        status = "ok"
    elif candidates:
        status = "partial"
    else:
        status = "gap"

    elapsed_ms = max(0, int((time.monotonic() - start) * 1000))
    envelope = {
        "schema_version": "candidate-handoff/v1",
        "producer": {
            "plugin": "harness-config",
            "skill": "audit-instructions",
            "script": "skills/audit-instructions/scripts/instruction-inventory.py",
        },
        "repo": _repo_identity(root),
        "status": status,
        "elapsed_ms": elapsed_ms,
        "candidates": candidates,
        "gaps": gaps,
    }
    print(json.dumps(envelope, indent=2))
    return 0


if __name__ == "__main__":
    if sys.version_info < MIN_PYTHON:
        print(
            f"instruction-inventory.py needs Python {MIN_PYTHON[0]}.{MIN_PYTHON[1]} or later",
            file=sys.stderr,
        )
        sys.exit(2)
    sys.exit(main(sys.argv[1:]))
