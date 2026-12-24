#!/usr/bin/env python3
"""Assemble and render `code-metrics/v3` report documents (design thread T5).

Four subcommands, all standard library:

  report.py thresholds --config <resolved.json> --measures m1,m2
      Print the `thresholds[]` entries for the named measures: the reference
      value read from the resolved config, its provenance, and the layer that
      supplied it (`_layers` in the config, else "bundled default").

  report.py assemble --skill <name> --scope <scope.json> --run <run.jsonl>
                     --measures <measures.jsonl> --thresholds <thresholds.json>
                     [--excluded <excluded.jsonl>] [--root <dir>]
      Print the report document: `run[]` is the coverage-of-this-run table,
      `measures[]` gains `over_reference`, `summary` counts, `unavailable[]`
      lists every non-ok language/measure, and `status` is complete, partial, or
      empty. A value that was not measured is `null`, never zero. A `partial`
      run row counts as measured, so a language that skipped every file is
      `partial`, not `empty`.

  report.py render [--document <path>] [--rollup-depth <n>] [< report.json]
      Print the markdown rendering of a report document read from stdin. The
      table joins the rows every collector produced for one function into one
      line (the JSON keeps one row per collector), lists rows over a reference
      first by how far past it they sit, then the next EXTRA_RENDERED_ROWS,
      and never passes MAX_RENDERED_ROWS;
      `--document` names the file the caller persisted the whole document to,
      so the cap line and the summary can point at it. A duplication document
      (clone-group rows, or `skill` audit-duplication) lists groups largest
      first, adds a `## Rollup` section with per-language and per-directory tables
      (directories to `--rollup-depth`, default 2), and summarizes as
      `Files with clones`; every other document renders as it always has.

  report.py anchor --root <dir> --kind repository|directory [< report.json]
      Make every measured path (`measures[].file`, `instances[].file`,
      `replicas.files`, `excluded[].instances[].file`, `run[].missing` and the
      `; missing:` note in `run[].reason`) relative to `--root`, record that
      root as `root.kind` and `root.path`, record the directory the audit ran
      from as `scan_root` (relative to the root, `.` when equal), and
      recompute `summary`. A document that already carries `root` is printed
      unchanged.

  report.py resummarize [--root <dir>] [< report.json]
      Recompute `summary` from `measures[]` and print the document; for a
      skill that drops rows after assembly (a duplication registry moving
      clone groups into `excluded[]`). Clone-group rows (`instances[]`) add
      `summary.duplicated_lines`, `summary.clone_groups`, `summary.by_language`,
      and `summary.by_directory` (paths made relative to `--root`).

Exit 0 on success, 2 on a usage error or unreadable input.
"""

from __future__ import annotations

import argparse
import datetime as _dt
import functools
import json
import sys
from pathlib import Path
from typing import TYPE_CHECKING, Any, NamedTuple

from pathglob import root_relative

if TYPE_CHECKING:
    from collections.abc import Callable

MIN_PYTHON = (3, 12) if sys.platform == "win32" else (3, 9)
SCHEMA = "code-metrics/v3"
ROOT_KINDS = ("repository", "directory")
RUN_STATUSES = ("ok", "partial", "unavailable", "not-applicable", "deferred")
MAX_RENDERED_ROWS = 200
EXTRA_RENDERED_ROWS = 20
COLLECT_FAILED = "collect failed (exit 3)"
NO_ARTIFACT = "no coverage artifact found"


def _read_json(path: str) -> Any:
    with Path(path).open(encoding="utf-8") as handle:
        return json.load(handle)


def _read_jsonl(path: str | None) -> list[dict[str, Any]]:
    if not path:
        return []
    rows: list[dict[str, Any]] = []
    with Path(path).open(encoding="utf-8") as handle:
        for line_number, line in enumerate(handle, 1):
            line = line.strip()
            if not line:
                continue
            try:
                rows.append(json.loads(line))
            except json.JSONDecodeError as exc:
                raise SystemExit(f"{path}:{line_number}: not JSON: {exc}") from exc
    return rows


def _language_measure(row: dict[str, Any]) -> str:
    return f"{row.get('language', '*')}/{row.get('measure', '*')}"


def _dig(config: dict[str, Any], dotted: str) -> Any:
    node: Any = config
    for part in dotted.split("."):
        if not isinstance(node, dict) or part not in node:
            return None
        node = node[part]
    return node


def thresholds(config: dict[str, Any], measures: list[str]) -> list[dict[str, Any]]:
    layers = config.get("_layers") or {}
    out: list[dict[str, Any]] = []
    for entry in config.get("thresholds", []):
        if entry.get("measure") not in measures:
            continue
        key = entry["config_key"]
        out.append(
            {
                "measure": entry["measure"],
                "value_key": entry.get("value_key", entry["measure"]),
                "direction": entry.get("direction", "at_or_above"),
                "reference": _dig(config, key),
                "provenance": entry.get("provenance", ""),
                "layer": layers.get(key, "bundled default"),
            }
        )
    return out


def _over(threshold: dict[str, Any], value: Any) -> bool:
    reference = threshold.get("reference")
    if not _is_number(value) or not _is_number(reference):
        return False
    if threshold.get("direction") == "below":
        return value < reference
    return value >= reference


def _ancestors(path: str) -> list[str]:
    parts = path.split("/")[:-1]
    return ["."] + ["/".join(parts[: index + 1]) for index in range(len(parts))]


def _tally(buckets: dict[str, dict[str, int]], key: str, lines: int) -> None:
    bucket = buckets.setdefault(key, {"groups": 0, "duplicated_lines": 0})
    bucket["groups"] += 1
    bucket["duplicated_lines"] += lines


def _record_clone_group(
    row: dict[str, Any],
    root: str,
    files: set[str],
    by_language: dict[str, dict[str, int]],
    by_directory: dict[str, dict[str, int]],
) -> int:
    instances = row["instances"]
    lines = (row.get("values") or {}).get("lines")
    counted = int(lines) if _is_number(lines) else 0
    for instance in instances:
        if instance.get("file"):
            files.add(instance["file"])
    _tally(by_language, str(row.get("language") or "*"), counted)
    first = root_relative(str(instances[0].get("file") or ""), root)
    for directory in _ancestors(first):
        _tally(by_directory, directory, counted)
    return counted


def summarize(measures: list[dict[str, Any]], root: str = "") -> dict[str, Any]:
    """The `summary` block, derived from `measures[]` alone so a skill that
    drops rows after assembly (a duplication registry exclusion) can recompute
    it through the `resummarize` verb. Counts use each row's `over_reference`
    list as assembled; clone-group rows (those carrying `instances[]`) add
    `duplicated_lines` (sum of `values.lines`, each group counted once) and
    `clone_groups`, and their instance files count toward `files`.

    Clone-group rows also add `by_language` (language to `{groups, duplicated_lines}`)
    and `by_directory` (the same shape for `.` and every ancestor directory of
    each group's first instance, made relative to `root`). A group counts once
    per ancestor, so a parent includes its children and the rows cannot be
    summed, while `by_directory["."]` and the per-language sum both restate the
    totals."""
    files: set[str] = set()
    by_language: dict[str, dict[str, int]] = {}
    by_directory: dict[str, dict[str, int]] = {}
    functions: dict[tuple[str, str], set[int]] = {}
    over_counts: dict[str, int] = {}
    duplicated_lines = 0
    clone_groups = 0
    for row in measures:
        if row.get("file"):
            files.add(row["file"])
        for replica in (row.get("replicas") or {}).get("files") or []:
            if replica:
                files.add(replica)
        if row.get("function"):
            starts = functions.setdefault(
                (row.get("file") or "", row["function"]), set()
            )
            start = row.get("start_line")
            if _is_line(start):
                starts.add(start)
        for measure in row.get("over_reference", []):
            over_counts[measure] = over_counts.get(measure, 0) + 1
        if row.get("instances"):
            clone_groups += 1
            duplicated_lines += _record_clone_group(
                row, root, files, by_language, by_directory
            )
    summary: dict[str, Any] = {
        "files": len(files),
        "functions": sum(max(1, len(starts)) for starts in functions.values()),
        "over_reference": over_counts,
    }
    if clone_groups:
        summary["duplicated_lines"] = duplicated_lines
        summary["clone_groups"] = clone_groups
        summary["by_language"] = by_language
        summary["by_directory"] = by_directory
    return summary


def files_excluded_only(
    measures: list[dict[str, Any]], excluded: list[dict[str, Any]]
) -> int:
    """Files that appear only inside sanctioned-replication exclusions.

    ``summary.files`` counts surviving rows. A total exclusion therefore reports
    zero files with clones while the scope header still counts every scanned
    file. This count is the files in excluded groups that no surviving clone
    row still names, so the summary states that population instead of dropping it.
    """
    surviving = {
        instance.get("file")
        for row in measures
        for instance in row.get("instances") or []
        if isinstance(instance, dict) and instance.get("file")
    }
    only = {
        instance.get("file")
        for group in excluded
        for instance in group.get("instances") or []
        if isinstance(instance, dict) and instance.get("file")
    } - surviving
    return len(only)


def _summary(
    measures: list[dict[str, Any]], excluded: list[dict[str, Any]], root: str = ""
) -> dict[str, Any]:
    summary = summarize(measures, root)
    count = files_excluded_only(measures, excluded)
    if count:
        summary["files_excluded_only"] = count
    return summary


_MISSING_SHOWN = 5


def _missing_note(paths: list[str]) -> str:
    """The `; missing:` suffix a coverage run row carries.

    The first few paths ride on the reason and the count of the rest follows;
    the row's `missing` list carries every one. `MISSING_SHOWN` in the
    coverage join is the same cap.
    """
    if not paths:
        return ""
    shown = ", ".join(paths[:_MISSING_SHOWN])
    if len(paths) > _MISSING_SHOWN:
        shown += f", +{len(paths) - _MISSING_SHOWN} more in the JSON"
    return f"; missing: {shown}"


def _anchor_path(path: Any, rebase: Callable[[str], str]) -> Any:
    return rebase(path) if isinstance(path, str) and path else path


def _rebase_instances(rows: Any, rebase: Callable[[str], str]) -> None:
    for instance in rows or []:
        if isinstance(instance, dict):
            instance["file"] = _anchor_path(instance.get("file"), rebase)


def _anchor_measures_and_excluded(
    doc: dict[str, Any], rebase: Callable[[str], str]
) -> None:
    for row in doc.get("measures") or []:
        if "file" in row:
            row["file"] = _anchor_path(row["file"], rebase)
        _rebase_instances(row.get("instances"), rebase)
        replicas = row.get("replicas")
        if isinstance(replicas, dict):
            replicas["files"] = [
                _anchor_path(item, rebase) for item in replicas.get("files") or []
            ]
    for group in doc.get("excluded") or []:
        _rebase_instances(group.get("instances"), rebase)


def _anchor_run_rows(doc: dict[str, Any], rebase: Callable[[str], str]) -> None:
    notes: list[tuple[str, str]] = []
    for row in doc.get("run") or []:
        missing = row.get("missing")
        if isinstance(missing, list):
            anchored = sorted(_anchor_path(item, rebase) for item in missing)
            notes.append((_missing_note(missing), _missing_note(anchored)))
            row["missing"] = anchored
    for row in doc.get("run") or []:
        reason = row.get("reason")
        if isinstance(reason, str):
            for old, new in notes:
                if old and reason.endswith(old):
                    reason = reason[: -len(old)] + new
                    break
            row["reason"] = reason


def anchor_document(doc: dict[str, Any], root: str, kind: str) -> dict[str, Any]:
    """Make measured paths relative to `root` and record that root.

    A cwd-relative path is joined onto the working directory first
    (`root_relative`), so a run from a subdirectory and a run from the root
    name a file the same way; `scan_root` alone says where the run started.
    A second call is a no-op once `root` is recorded, so a dispatcher and the
    entry point that emits its output can both call this without joining an
    already-relative path onto the working directory again.
    """
    existing = doc.get("root")
    if isinstance(existing, dict) and existing.get("kind") and existing.get("path"):
        return doc
    if kind not in ROOT_KINDS:
        raise SystemExit(f"anchor kind must be one of {ROOT_KINDS}, got {kind!r}")
    text = root.replace("\\", "/")
    if not text:
        raise SystemExit("anchor needs a root path")
    root_text = text.rstrip("/")
    if not root_text or root_text.endswith(":"):
        root_text += "/"

    rebase = functools.cache(functools.partial(root_relative, root=root_text))
    _anchor_measures_and_excluded(doc, rebase)
    _anchor_run_rows(doc, rebase)
    doc["root"] = {"kind": kind, "path": root_text}
    doc["scan_root"] = root_relative(str(Path.cwd()), root_text)
    previous = doc.get("summary") or {}
    measures = doc.get("measures") or []
    summary = _summary(measures, doc.get("excluded") or [])
    for key in ("duplicated_lines", "clone_groups", "by_language", "by_directory"):
        if key in previous and key not in summary:
            summary[key] = previous[key]
    doc["summary"] = summary
    return doc


class ReportInputs(NamedTuple):
    scope: dict[str, Any]
    run: list[dict[str, Any]]
    measures: list[dict[str, Any]]
    threshold_entries: list[dict[str, Any]]
    excluded: list[dict[str, Any]]
    root: str = ""


def assemble(skill: str, inputs: ReportInputs) -> dict[str, Any]:
    for row in inputs.run:
        if row.get("status") not in RUN_STATUSES:
            raise SystemExit(f"run row has an unknown status: {row!r}")
        if row.get("status") != "ok" and not row.get("reason"):
            raise SystemExit(f"non-ok run row without a reason: {row!r}")
    for row in inputs.measures:
        values = row.setdefault("values", {})
        row["over_reference"] = [
            threshold["measure"]
            for threshold in inputs.threshold_entries
            if _over(threshold, values.get(threshold["value_key"]))
        ]
    ok_rows = [row for row in inputs.run if row.get("status") in ("ok", "partial")]
    partial_rows = [row for row in inputs.run if row.get("status") == "partial"]
    settled = [
        row for row in inputs.run if row.get("status") in ("ok", "not-applicable")
    ]
    if not ok_rows or (not inputs.measures and not partial_rows):
        status = "empty"
    elif len(settled) == len(inputs.run):
        status = "complete"
    else:
        status = "partial"
    return {
        "schema": SCHEMA,
        "skill": skill,
        "generated_at": _dt.datetime.now(_dt.timezone.utc).strftime(
            "%Y-%m-%dT%H:%M:%SZ"
        ),
        "status": status,
        "scope": inputs.scope,
        "run": inputs.run,
        "thresholds": list(inputs.threshold_entries),
        "measures": inputs.measures,
        "summary": _summary(inputs.measures, inputs.excluded, inputs.root),
        "excluded": inputs.excluded,
        "unavailable": [
            _language_measure(row)
            for row in inputs.run
            if row.get("status") == "unavailable"
        ],
    }


def _primary_threshold(
    thresholds_: list[dict[str, Any]], keys: list[str]
) -> dict[str, Any] | None:
    for entry in thresholds_:
        if entry.get("value_key") == "crap" and "crap" in keys:
            return entry
    for entry in thresholds_:
        if entry.get("value_key") in keys:
            return entry
    return None


def _primary_rank(primary: dict[str, Any] | None, row: dict[str, Any]) -> tuple:
    key = primary.get("value_key") if primary else None
    value = (row.get("values") or {}).get(key) if key else None
    if not _is_number(value):
        return (1, 0)
    return (0, value if primary.get("direction") == "below" else -value)


def _coverage_rank(row: dict[str, Any]) -> tuple:
    values = row.get("values") or {}
    if "crap" not in values and "coverage_pct" not in values:
        return (0, 0, False, 0)
    crap = values.get("crap")
    coverage = values.get("coverage_pct")
    group = (0 if _is_number(crap) else 1) if row.get("function") else 2
    return (
        group,
        -crap if _is_number(crap) else 0,
        not _is_number(coverage),
        coverage if _is_number(coverage) else 0,
    )


def _fmt(value: Any) -> str:
    if value is None:
        return "null"
    if isinstance(value, float):
        return f"{value:.2f}".rstrip("0").rstrip(".")
    return str(value)


def _is_duplication(doc: dict[str, Any]) -> bool:
    return doc.get("skill") == "audit-duplication" or any(
        row.get("instances") for row in doc.get("measures", [])
    )


def _depth(directory: str) -> int:
    return 0 if directory == "." else directory.count("/") + 1


def _clone_sort_key(row: dict[str, Any]) -> tuple[int, int, str]:
    values = row.get("values") or {}
    instances = row.get("instances") or [{}]

    def number(value: Any) -> int:
        return int(value) if isinstance(value, (int, float)) else 0

    return (
        -number(values.get("lines")),
        -number(values.get("tokens")),
        str(instances[0].get("file") or ""),
    )


def _is_number(value: Any) -> bool:
    return isinstance(value, (int, float)) and not isinstance(value, bool)


def _is_line(value: Any) -> bool:
    return isinstance(value, int) and not isinstance(value, bool)


def _union(first: Any, second: Any) -> list[Any]:
    merged = list(first or [])
    for item in second or []:
        if item not in merged:
            merged.append(item)
    return merged


def _merge_into(target: dict[str, Any], row: dict[str, Any]) -> bool:
    values = target.setdefault("values", {})
    incoming = row.get("values") or {}
    for key, value in incoming.items():
        if value is None or key not in values or values[key] is None:
            continue
        if values[key] != value:
            return False
    for key, value in incoming.items():
        if values.get(key) is None:
            values[key] = value
    for field in ("start_line", "end_line"):
        if target.get(field) is None and row.get(field) is not None:
            target[field] = row[field]
    target["labels"] = _union(target.get("labels"), row.get("labels"))
    collectors = [c for c in str(target.get("collector") or "").split(", ") if c]
    incoming_collector = str(row.get("collector") or "")
    if incoming_collector and incoming_collector not in collectors:
        collectors.append(incoming_collector)
    target["collector"] = ", ".join(collectors)
    target["over_reference"] = _union(
        target.get("over_reference"), row.get("over_reference")
    )
    if row.get("replicas") and not target.get("replicas"):
        target["replicas"] = row["replicas"]
    return True


def join_rows(measures: list[dict[str, Any]]) -> list[dict[str, Any]]:
    """One rendered row per function, whatever number of collectors measured it.

    The JSON document keeps one row per collector because each row names the
    tool that produced it; a reader of the table wants the function once with
    every number beside it. Rows join on file, function, and start line. A row
    that reports no start line (radon's Halstead rows) joins the one function
    of that name in the file when there is exactly one, and stays its own row
    when the name is ambiguous, which mirrors how `summarize` counts. Clone
    groups (`instances[]`) are never joined.
    """
    starts: dict[tuple[str, str], set[int]] = {}
    for row in measures:
        if row.get("function") and row.get("instances") is None:
            key = (row.get("file") or "", row["function"])
            start = row.get("start_line")
            if _is_line(start):
                starts.setdefault(key, set()).add(start)
    joined: list[dict[str, Any]] = []
    by_key: dict[tuple[Any, ...], list[dict[str, Any]]] = {}
    for row in measures:
        if row.get("instances"):
            joined.append(dict(row))
            continue
        file = row.get("file") or ""
        function = row.get("function")
        start = row.get("start_line")
        if function and not _is_line(start):
            known = starts.get((file, function), set())
            start = next(iter(known)) if len(known) == 1 else None
        key = (file, function, start, row.get("language"))
        candidates = by_key.setdefault(key, [])
        for candidate in candidates:
            if _merge_into(candidate, row):
                break
        else:
            fresh = dict(row)
            fresh["values"] = dict(row.get("values") or {})
            fresh["labels"] = list(row.get("labels") or [])
            fresh["over_reference"] = list(row.get("over_reference") or [])
            if fresh.get("start_line") is None and start is not None:
                fresh["start_line"] = start
            candidates.append(fresh)
            joined.append(fresh)
    return joined


def _over_distance(row: dict[str, Any], references: dict[str, Any]) -> float:
    worst = 0.0
    values = row.get("values") or {}
    for measure in row.get("over_reference") or []:
        value = values.get(measure)
        reference = references.get(measure)
        if _is_number(value) and _is_number(reference):
            worst = max(worst, abs(float(value) - float(reference)))
        elif _is_number(value):
            worst = max(worst, float(value))
    return worst


def _render_header_and_coverage(doc: dict[str, Any], duplication: bool) -> list[str]:
    lines: list[str] = []
    status = doc.get("status", "empty")
    headline = "Measured nothing" if status == "empty" else f"Status: {status}"
    scope = doc.get("scope", {})
    lines.append(f"# code-metrics: {doc.get('skill', '?')}")
    lines.append("")
    detector_rows = [
        row
        for row in doc.get("run", [])
        if row.get("measure") == "duplication" and row.get("status") != "not-applicable"
    ]
    if (
        duplication
        and detector_rows
        and all(row.get("status") == "unavailable" for row in detector_rows)
    ):
        hint = next((row.get("hint") for row in detector_rows if row.get("hint")), "")
        lines.append(
            "No clone detector ran in any language"
            + (f": {hint}" if hint else "")
            + ". Run `/code-metrics:setup` to install one."
        )
        lines.append("")
    lines.append(
        f"{headline}. Scope: {scope.get('mode', '?')}"
        + (f" against `{scope['base']}`" if scope.get("base") else "")
        + f", {scope.get('files', 0)} file(s)"
        + (
            f", {scope['unclassified']} in no language"
            if scope.get("unclassified")
            else ""
        )
        + (f", {scope['excluded']} excluded" if scope.get("excluded") else "")
        + "."
        + (
            " No files differ from that merge-base and none are uncommitted; "
            "pass paths or `--all` to widen the scope."
            if scope.get("mode") == "change" and not scope.get("files")
            else ""
        )
    )
    root_info = doc.get("root")
    if isinstance(root_info, dict) and root_info.get("path"):
        lines.append("")
        lines.append(
            f"Paths are relative to the {root_info.get('kind')} root `{root_info['path']}`."
        )
    lines.extend(
        [
            "",
            "## Coverage of this run",
            "",
            "| Language | Measure | Collector | Status | Reason |",
            "|---|---|---|---|---|",
            *(
                f"| {row.get('language', '*')} | {row.get('measure', '*')} | "
                f"{row.get('collector') or ''} | {row.get('status')} | {row.get('reason') or ''} |"
                for row in doc.get("run", [])
            ),
        ]
    )
    thresholds_ = doc.get("thresholds", [])
    if thresholds_:
        lines.extend(
            [
                "",
                "## References",
                "",
                "| Measure | Reference | Provenance | Layer |",
                "|---|---|---|---|",
                *(
                    f"| {entry['measure']} | {_fmt(entry.get('reference'))} | "
                    f"{entry.get('provenance', '')} | {entry.get('layer', '')} |"
                    for entry in thresholds_
                ),
                "",
                "A reference is a value to count against, never a bar: no finding, severity, or exit "
                "code follows from it.",
            ]
        )
    return lines


def _format_measure_where(row: dict[str, Any]) -> str:
    where = row.get("file") or ""
    if row.get("instances"):
        where = ", ".join(
            f"{i.get('file', '')}:{i.get('start_line', '?')}-{i.get('end_line', '?')}"
            for i in row["instances"]
        )
    replicas = row.get("replicas") or {}
    if _is_number(replicas.get("count")) and replicas["count"] > 1:
        where += f" (+{int(replicas['count']) - 1} replicas)"
    return where


def _render_measures_section(
    doc: dict[str, Any],
    measures: list[dict[str, Any]],
    duplication: bool,
    document_path: str | None,
) -> list[str]:
    if not measures:
        return []
    thresholds_ = doc.get("thresholds", [])
    references = {entry.get("measure"): entry.get("reference") for entry in thresholds_}
    keys = list(dict.fromkeys(k for row in measures for k in row.get("values", {})))
    lines = [
        "",
        "## Measures",
        "",
        "| File | Function | Language | Labels | "
        + " | ".join(keys)
        + " | Over reference |",
        "|" + "---|" * (5 + len(keys)),
    ]
    primary = _primary_threshold(thresholds_, keys)
    ordered = (
        sorted(measures, key=_clone_sort_key)
        if duplication
        else sorted(
            measures,
            key=lambda r: (
                0 if "language-total" in (r.get("labels") or []) else 1,
                -len(r.get("over_reference", [])),
                -_over_distance(r, references),
                _coverage_rank(r),
                _primary_rank(primary, r),
                r.get("file") or "",
                r.get("start_line") or 0,
            ),
        )
    )
    halstead_zero = False
    always = sum(
        1
        for row in measures
        if row.get("over_reference") or "language-total" in (row.get("labels") or [])
    )
    limit = min(always + EXTRA_RENDERED_ROWS, MAX_RENDERED_ROWS)
    for shown, row in enumerate(ordered):
        if shown >= limit:
            remaining = len(measures) - shown
            where_full = (
                f"{remaining} more rows in the JSON document at {document_path}"
                if document_path
                else f"{remaining} more rows; re-run with --json for the full document"
            )
            if primary:
                where_full += (
                    f"; the {limit} shown are those over a reference "
                    f"first, then the top by {primary['value_key']}"
                )
            lines.append(
                f"| ... | | | | {' | '.join('' for _ in keys)} | {where_full} |"
            )
            break
        values = row.get("values", {})
        if any(k.startswith("halstead") and values.get(k) == 0 for k in keys):
            halstead_zero = True
        lines.append(
            f"| {_format_measure_where(row)} | {row.get('function') or ''} | {row.get('language', '')} | "
            f"{', '.join(row.get('labels') or [])} | "
            + " | ".join(_fmt(values.get(k)) for k in keys)
            + f" | {', '.join(row.get('over_reference', []))} |"
        )
    if halstead_zero:
        lines.extend(
            [
                "",
                "A Halstead value of 0 is a measurement, not a missing one: the collector "
                "found no operators or operands in that function.",
            ]
        )
    return lines


def _render_rollup_section(doc: dict[str, Any], rollup_depth: int) -> list[str]:
    summary = doc.get("summary", {})
    by_language = summary.get("by_language") or {}
    by_directory = summary.get("by_directory") or {}
    if not (by_language or by_directory):
        return []
    return [
        "",
        "## Rollup",
        "",
        "| Language | Clone groups | Duplicated lines |",
        "|---|---|---|",
        *(
            f"| {language} | {bucket.get('groups', 0)} | {bucket.get('duplicated_lines', 0)} |"
            for language, bucket in sorted(by_language.items())
        ),
        "",
        f"| Directory (to depth {rollup_depth}) | Clone groups | Duplicated lines |",
        "|---|---|---|",
        *(
            f"| {directory} | {bucket.get('groups', 0)} | {bucket.get('duplicated_lines', 0)} |"
            for directory, bucket in sorted(by_directory.items())
            if _depth(directory) <= rollup_depth
        ),
        "",
        "A group is attributed to every directory above its first instance, so a parent "
        "includes its children and the directory rows cannot be summed; `.` restates the "
        "totals. The JSON carries every directory.",
    ]


def _render_summary_notes(
    doc: dict[str, Any],
    measures: list[dict[str, Any]],
    duplication: bool,
    document_path: str | None,
) -> list[str]:
    lines: list[str] = []
    scope = doc.get("scope", {})
    replicated_rows = [r for r in measures if (r.get("replicas") or {}).get("count")]
    if replicated_rows:
        standing_for = sum(int(r["replicas"]["count"]) for r in replicated_rows)
        lines.append(
            f"Replicated files collapsed by a sanctioned-replication registry: "
            f"{len(replicated_rows)} row(s) standing for {standing_for} files."
        )
    exclusions = scope.get("exclusions") or []
    if exclusions:
        lines.append(
            "Excluded by scope.exclude: "
            + ", ".join(
                f"`{e.get('pattern', '')}` {e.get('files', 0)}" for e in exclusions
            )
            + "."
        )
    if doc.get("unavailable"):
        lines.append("Unavailable: " + ", ".join(doc["unavailable"]) + ".")
    failed = [
        row for row in doc.get("run", []) if COLLECT_FAILED in (row.get("reason") or "")
    ]
    if failed:
        named = [
            f"{_language_measure(row)} ({row.get('collector') or (row.get('reason') or '').split(':', 1)[0]})"
            for row in failed
        ]
        lines.append(
            "Exit 3: a collector ran and produced nothing parseable: "
            + "; ".join(named)
            + ". The run table carries its output."
        )
    partial = [
        _language_measure(row)
        for row in doc.get("run", [])
        if row.get("status") == "partial"
    ]
    if duplication and partial:
        lines.append("Partial: " + ", ".join(partial) + ".")
    if document_path:
        lines.append(f"Full document: {document_path}")
    if any(NO_ARTIFACT in (row.get("reason") or "") for row in doc.get("run", [])):
        lines.append(
            "No coverage artifact was found, so no line was measured. The "
            '"Getting a first artifact" table in the code-metrics plugin README '
            "names, per language, the producer that writes one and the command shape; "
            "this skill runs none of them."
        )
    return lines


def _render_summary_section(
    doc: dict[str, Any],
    measures: list[dict[str, Any]],
    duplication: bool,
    document_path: str | None,
) -> list[str]:
    summary = doc.get("summary", {})
    lines = ["", "## Summary", ""]
    if duplication:
        lines.append(f"Files with clones: {summary.get('files', 0)}.")
    else:
        lines.append(
            f"Files: {summary.get('files', 0)}. "
            + (
                f"Functions: {summary['functions']}. "
                if summary.get("functions")
                else ""
            )
            + "Over reference: "
            + (
                ", ".join(
                    f"{k} {v}" for k, v in summary.get("over_reference", {}).items()
                )
                or "none"
            )
            + "."
        )
    if "duplicated_lines" in summary:
        lines.append(
            f"Duplicated lines: {summary['duplicated_lines']} in "
            f"{summary.get('clone_groups', 0)} clone group(s)."
        )
    if doc.get("excluded"):
        excluded_line = (
            f"Excluded by a sanctioned-replication registry: {len(doc['excluded'])}."
        )
        counted = files_excluded_only(doc.get("measures", []), doc["excluded"])
        if counted:
            excluded_line += (
                f" Files with clones counts surviving groups only, so the "
                f"{counted} file(s) holding nothing but excluded groups are "
                "left out of it (summary.files_excluded_only); the scope's file "
                "count is every file scanned."
            )
        lines.append(excluded_line)
    elif duplication:
        lines.append(
            "Excluded by a sanctioned-replication registry: 0 (no registry configured, or "
            "none matched)."
        )
    lines.extend(_render_summary_notes(doc, measures, duplication, document_path))
    return lines


def render(
    doc: dict[str, Any], document_path: str | None = None, rollup_depth: int = 2
) -> str:
    duplication = _is_duplication(doc)
    measures = join_rows(doc.get("measures", []))
    lines = _render_header_and_coverage(doc, duplication)
    lines.extend(_render_measures_section(doc, measures, duplication, document_path))
    if duplication:
        lines.extend(_render_rollup_section(doc, rollup_depth))
    lines.extend(_render_summary_section(doc, measures, duplication, document_path))
    return "\n".join(lines) + "\n"


def main(argv: list[str]) -> int:
    parser = argparse.ArgumentParser(prog="report.py")
    sub = parser.add_subparsers(dest="command", required=True)
    p_thresholds = sub.add_parser("thresholds")
    p_thresholds.add_argument("--config", required=True)
    p_thresholds.add_argument("--measures", required=True)
    p_asm = sub.add_parser("assemble")
    p_asm.add_argument("--skill", required=True)
    p_asm.add_argument("--scope", required=True)
    p_asm.add_argument("--run", required=True)
    p_asm.add_argument("--measures", required=True)
    p_asm.add_argument("--thresholds", required=True)
    p_asm.add_argument("--excluded")
    p_asm.add_argument("--root", default="")
    p_render = sub.add_parser("render")
    p_render.add_argument("--document")
    p_render.add_argument("--rollup-depth", type=int, default=2)
    p_res = sub.add_parser("resummarize")
    p_res.add_argument("--root", default="")
    p_anchor = sub.add_parser("anchor")
    p_anchor.add_argument("--root", required=True)
    p_anchor.add_argument("--kind", required=True, choices=ROOT_KINDS)
    args = parser.parse_args(argv)
    if args.command == "thresholds":
        config = _read_json(args.config)
        print(json.dumps(thresholds(config, args.measures.split(",")), indent=2))
        return 0
    if args.command == "assemble":
        doc = assemble(
            args.skill,
            ReportInputs(
                scope=_read_json(args.scope),
                run=_read_jsonl(args.run),
                measures=_read_jsonl(args.measures),
                threshold_entries=_read_json(args.thresholds),
                excluded=_read_jsonl(args.excluded),
                root=args.root,
            ),
        )
        print(json.dumps(doc, indent=2))
        return 0
    doc = json.load(sys.stdin)
    if args.command == "anchor":
        print(json.dumps(anchor_document(doc, args.root, args.kind), indent=2))
        return 0
    if args.command == "resummarize":
        doc["summary"] = _summary(
            doc.get("measures", []), doc.get("excluded") or [], args.root
        )
        print(json.dumps(doc, indent=2))
        return 0
    sys.stdout.write(render(doc, args.document, args.rollup_depth))
    return 0


if __name__ == "__main__":
    if sys.version_info < MIN_PYTHON:
        print(
            f"report.py needs Python {MIN_PYTHON[0]}.{MIN_PYTHON[1]} or later",
            file=sys.stderr,
        )
        sys.exit(2)
    try:
        sys.exit(main(sys.argv[1:]))
    except (OSError, json.JSONDecodeError) as exc:
        print(f"report.py: {exc}", file=sys.stderr)
        sys.exit(2)
