from __future__ import annotations

import hashlib
import json
import re
import sys
import time
from pathlib import Path
from typing import Any
from urllib.parse import urlsplit, urlunsplit

(
    tmp_dir,
    target_dir,
    start_ms_s,
    inv_rc,
    merge_rc,
    entry_rc,
    lint_rc,
    managed_rc,
    block_rc,
    ran_any,
    ran_managed,
    want_block,
) = sys.argv[1:13]


def read_text(name: str) -> str:
    path = Path(tmp_dir, name)
    if not path.exists():
        return ""
    return path.read_text(encoding="utf-8", errors="replace")


def strip_userinfo(url: str) -> str:
    if "://" in url:
        parts = urlsplit(url)
        host = re.sub(r":[0-9]+$", "", parts.netloc.rsplit("@", 1)[-1])
        return urlunsplit((parts.scheme, host, parts.path, "", ""))
    if not url.startswith("/"):
        return re.sub(r"^[^/]+@", "", url)
    return url


def repo_identity(url: str, root: str) -> str:
    m = re.search(r"[:/]([^/:]+/[^/]+?)(?:\.git)?/?$", strip_userinfo(url.strip()))
    if m and "@" not in m.group(1):
        return m.group(1)
    return str(Path(root).resolve())


def short_hash(text: str) -> str:
    return hashlib.sha256(text.encode("utf-8")).hexdigest()[:12]


def rel_path_or_dot(path_str: str) -> str:
    if not path_str or path_str == "-":
        return "."
    path = Path(path_str).resolve()
    root = Path(target_dir).resolve()
    return path.relative_to(root).as_posix() if path.is_relative_to(root) else "."


candidates: list[dict[str, Any]] = []
gaps: list[dict[str, str]] = []
scope_paths: dict[str, str] = {}

records_txt = read_text("records.txt")
for line in records_txt.splitlines():
    parts = line.split(None, 3)
    if len(parts) >= 4 and parts[0] in (
        "managed",
        "user",
        "project",
        "local",
        "startdir-local",
    ):
        scope, surface, status, path_str = parts[0], parts[1], parts[2], parts[3]
        if scope not in scope_paths and status == "present":
            scope_paths[scope] = rel_path_or_dot(path_str)
        if status in ("unreadable", "invalid-json", "skipped"):
            gaps.append(
                {
                    "code": f"scope-{status}",
                    "surface": f"{scope}:{surface}",
                    "detail": f"permission surface {scope}:{surface} status is {status} ({path_str})",
                }
            )

for rc, name, stage, code in (
    (inv_rc, "inv", "permission-state", "inventory-failed"),
    (merge_rc, "merge", "permission-merge", "stage-failed"),
    (entry_rc, "entry", "automode-entry-diff", "stage-failed"),
    (lint_rc, "lint", "permission-plane-lint", "stage-failed"),
    (managed_rc, "managed", "managed-conformance", "stage-failed"),
    (block_rc, "block", "automode-block-lint", "stage-failed"),
):
    if int(rc) != 0:
        err = read_text(f"{name}.err").strip() or f"{stage}.sh exited {rc}"
        gaps.append({"code": code, "surface": stage, "detail": err})


def add_candidate(
    dimension: str,
    key: str,
    summary: str,
    evidence: str,
    extra: dict[str, Any] | None = None,
) -> None:
    extra = extra or {}
    candidates.append(
        {
            "id": f"{dimension}:{key}",
            "dimension": dimension,
            "summary": summary,
            "locations": [{"path": extra.get("path", ".")}],
            "evidence": evidence,
            "rung": 3,
            "confidence": "medium-low",
            **({"metrics": extra["metrics"]} if "metrics" in extra else {}),
            "size_hint": "S",
            "human_gated": True,
        }
    )


def read_stage(
    name: str, stage: str, summary_prefix: str, finding_prefix: str
) -> tuple[str | None, str, list[str]]:
    status: str | None = None
    summary_line = ""
    notes: list[str] = []
    for line in read_text(f"{name}.txt").splitlines():
        stripped = line.strip()
        if stripped.startswith(f"{name.upper()}-NOTE:"):
            notes.append(stripped)
            continue
        m = re.match(rf"^{summary_prefix}\b.*\bstatus=(\S+)", stripped)
        if m:
            status, summary_line = m.group(1), stripped
            continue
        if line.startswith(finding_prefix):
            add_candidate(stage, short_hash(line), line, line)
    return status, summary_line, notes


def status_slug(status: str) -> str:
    return re.sub(r"[^a-z0-9-]+", "-", status.lower()).strip("-") or "incomplete"


for line in read_text("lint.txt").splitlines():
    m = re.match(r"^finding\s+(\S+)\s+\[([^\]]+)\]\s+(\S+)\s+(.+)$", line)
    if not m:
        continue
    severity, check, scope, detail = m.groups()
    add_candidate(
        "permission-plane-lint",
        f"{check}:{scope}:{short_hash(detail)}",
        f"[{check}] ({scope}): {detail}",
        line,
        {
            "path": scope_paths.get(scope, "."),
            "metrics": {"severity": severity, "check": check, "scope": scope},
        },
    )

ran = int(ran_any) == 1
managed_status, managed_summary_line, managed_notes = read_stage(
    "managed",
    "managed-conformance",
    "managed conformance summary",
    "managed loosenable ",
)

if int(ran_managed) == 1 and int(managed_rc) == 0:
    if managed_status == "read":
        ran = True
    elif managed_status is not None:
        detail_notes = [
            n for n in managed_notes if "server-managed settings are fetched" not in n
        ]
        gaps.append(
            {
                "code": f"managed-conformance-{status_slug(managed_status)}",
                "surface": "managed-conformance",
                "detail": "; ".join(detail_notes) or managed_summary_line,
            }
        )
    else:
        gaps.append(
            {
                "code": "managed-conformance-missing-summary",
                "surface": "managed-conformance",
                "detail": "; ".join(managed_notes)
                or "managed-conformance.sh exited 0 without a summary status line",
            }
        )

for line in read_text("entry.txt").splitlines():
    m = re.match(r"^entry-diff\s+dropped\s+class=(\S+)\s+scopes=(\S+)\s+(.+)$", line)
    if not m:
        continue
    drop_class, scopes, rule = m.groups()
    first_scope = scopes.split(",")[0]
    add_candidate(
        "automode-entry-drop",
        f"{drop_class}:{short_hash(scopes + ':' + rule)}",
        f"Auto mode drops {drop_class} allow rule {rule} (scopes={scopes})",
        line,
        {
            "path": scope_paths.get(first_scope, "."),
            "metrics": {"class": drop_class, "scopes": scopes.split(","), "rule": rule},
        },
    )

block_status, block_summary_line, block_notes = read_stage(
    "block", "automode-block-lint", "automode summary", "finding "
)

if int(want_block) == 1 and int(block_rc) == 0:
    if block_status == "read":
        ran = True
        gaps.extend(
            {
                "code": "block-lint-partial",
                "surface": "automode-block-lint",
                "detail": note,
            }
            for note in block_notes
        )
    elif block_status == "partial":
        ran = True
        gaps.append(
            {
                "code": "block-lint-partial",
                "surface": "automode-block-lint",
                "detail": "; ".join(block_notes) or block_summary_line,
            }
        )
    elif block_status is not None:
        gaps.append(
            {
                "code": f"block-lint-{status_slug(block_status)}",
                "surface": "automode-block-lint",
                "detail": "; ".join(block_notes) or block_summary_line,
            }
        )
    else:
        gaps.append(
            {
                "code": "block-lint-missing-summary",
                "surface": "automode-block-lint",
                "detail": "; ".join(block_notes)
                or "automode-block-lint.sh exited 0 without a summary status line",
            }
        )

if not gaps:
    status = "ok"
elif ran:
    status = "partial"
else:
    status = "gap"
    candidates = []

elapsed_ms = (
    max(0, int(time.time() * 1000) - int(start_ms_s)) if start_ms_s.isdigit() else 0
)
print(
    json.dumps(
        {
            "schema_version": "candidate-handoff/v1",
            "producer": {
                "plugin": "harness-config",
                "skill": "audit-permission-state",
                "script": "skills/audit-permission-state/scripts/audit.sh",
            },
            "repo": repo_identity(read_text("origin.txt"), target_dir),
            "status": status,
            "elapsed_ms": elapsed_ms,
            "candidates": candidates,
            "gaps": gaps,
        },
        indent=2,
    )
)
