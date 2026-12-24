"""Report aggregation and CLI rendering for comment-census."""

from __future__ import annotations

import argparse
import json
import sys
from collections import defaultdict
from collections.abc import Callable
from pathlib import Path
from typing import NamedTuple


class CliConfig(NamedTuple):
    description: str
    code_ext_file: Path
    exit_usage: int
    exit_no_layer: int
    exit_no_extension_list: int
    code_extensions: Callable[[], set[str]]
    tracked_files: Callable[[list[Path], set[str] | None], list[Path]]
    census: Callable[[list[Path], str], tuple[list[dict], dict]]


def totals(records: list[dict], dedupe: bool) -> dict:
    chosen = records
    duplicates = 0
    if dedupe:
        by_hash: dict[str, dict] = {}
        for r in records:
            by_hash.setdefault(r["sha256"], r)
        chosen = list(by_hash.values())
        duplicates = len(records) - len(chosen)
    cl = sum(r.get("comment_lines", 0) for r in chosen)
    lines = sum(r.get("lines", 0) for r in chosen)
    cb = sum(r.get("comment_bytes", 0) for r in chosen)
    return {
        "files": len(chosen),
        "duplicate_copies_collapsed": duplicates,
        "comment_lines": cl,
        "lines": lines,
        "comment_ratio": round(cl / lines, 4) if lines else 0.0,
        "comment_bytes": cb,
        "approx_tokens": cb // 4,
        "unread_files": sum(1 for r in chosen if r.get("unread")),
    }


def by_language(records: list[dict]) -> list[dict]:
    agg: dict[str, dict] = defaultdict(
        lambda: {"files": 0, "comment_lines": 0, "lines": 0, "comment_bytes": 0}
    )
    for r in records:
        a = agg[r.get("language", "?")]
        a["files"] += 1
        a["comment_lines"] += r.get("comment_lines", 0)
        a["lines"] += r.get("lines", 0)
        a["comment_bytes"] += r.get("comment_bytes", 0)
    rows = [
        {
            "language": lang,
            **a,
            "comment_ratio": round(a["comment_lines"] / a["lines"], 4)
            if a["lines"]
            else 0.0,
        }
        for lang, a in agg.items()
    ]
    return sorted(rows, key=lambda r: (-r["comment_lines"], r["language"]))


def render(report: dict, top: int) -> str:
    out = []
    src = report["sources"]
    out.append(
        f"layers: comment_lines={src.get('comment_lines') or 'n/a'} "
        f"lines={src.get('lines') or 'n/a'} bytes={src.get('bytes') or 'n/a (pip install pygments)'} "
        f"complexity={src.get('complexity') or 'n/a (install scc)'}"
    )
    for key, label in (("raw", "raw   "), ("deduped", "deduped")):
        t = report[key]
        out.append(
            f"{label}: files={t['files']} comment_lines={t['comment_lines']} lines={t['lines']} "
            f"ratio={t['comment_ratio']:.1%} comment_bytes={t['comment_bytes']} approx_tokens={t['approx_tokens']}"
            + (
                f" (collapsed {t['duplicate_copies_collapsed']} byte-identical copies)"
                if key == "deduped"
                else ""
            )
        )
    out.append("tokens are an estimate: comment_bytes / 4")
    unread = report["deduped"].get("unread_files", 0)
    if unread:
        out.append(
            f"NOTE: {unread} file(s) no analyzer could read are counted as 0 comments — "
            "the totals above are a floor, not a measurement, for those files"
        )
    out.append("")
    out.append("language\tfiles\tcomment_lines\tlines\tratio\tcomment_bytes")
    out.extend(
        f"{r['language']}\t{r['files']}\t{r['comment_lines']}\t{r['lines']}\t{r['comment_ratio']:.1%}\t{r['comment_bytes']}"
        for r in report["by_language"]
    )
    if top:
        out.append("")
        out.append(f"top {top} files by comment_lines (deduplicated)")
        seen: set[str] = set()
        shown = 0
        for r in sorted(
            report["files"], key=lambda r: (-r.get("comment_lines", 0), r["path"])
        ):
            if r["sha256"] in seen:
                continue
            seen.add(r["sha256"])
            out.append(f"{r.get('comment_lines', 0)}\t{r.get('lines', 0)}\t{r['path']}")
            shown += 1
            if shown >= top:
                break
    if "delta" in report:
        d = report["delta"]
        out.append("")
        out.append(
            f"delta vs baseline (deduped): comment_lines {d['comment_lines']:+d}, "
            f"comment_bytes {d['comment_bytes']:+d}, approx_tokens {d['approx_tokens']:+d}"
        )
    return "\n".join(out)


def run_cli(argv: list[str] | None, cfg: CliConfig) -> int:
    ap = argparse.ArgumentParser(description=cfg.description)
    ap.add_argument(
        "paths",
        nargs="*",
        type=Path,
        help="files or directories; default: the current directory",
    )
    ap.add_argument(
        "--top", type=int, default=10, help="top-N files by comment lines (0 to omit)"
    )
    ap.add_argument(
        "--json",
        action="store_true",
        help="emit the full report as JSON (usable as a later --baseline)",
    )
    ap.add_argument(
        "--baseline",
        type=Path,
        help="a prior --json report to diff the deduplicated totals against",
    )
    ap.add_argument("--layer", choices=("auto", "scc", "pygments"), default="auto")
    args = ap.parse_args(argv)

    roots = args.paths or [Path()]
    for r in roots:
        if not r.exists():
            print(f"comment-census: no such path {r}", file=sys.stderr)
            return cfg.exit_usage
    try:
        code_ext = cfg.code_extensions()
    except (OSError, UnicodeDecodeError):
        print(
            f"comment-census: cannot read the extension list {cfg.code_ext_file}",
            file=sys.stderr,
        )
        return cfg.exit_no_extension_list
    files = cfg.tracked_files(roots, code_ext)
    records, sources = cfg.census(files, args.layer)
    if "error" in sources:
        print(f"comment-census: UNAVAILABLE: {sources['error']}", file=sys.stderr)
        return cfg.exit_no_layer
    report = {
        "sources": sources,
        "raw": totals(records, dedupe=False),
        "deduped": totals(records, dedupe=True),
        "by_language": by_language(records),
        "files": records,
        "token_estimate": "comment_bytes / 4",
    }
    if args.baseline:
        try:
            base = json.loads(args.baseline.read_text(encoding="utf-8"))["deduped"]
        except (OSError, ValueError, KeyError) as exc:
            print(f"comment-census: baseline unreadable: {exc}", file=sys.stderr)
            return cfg.exit_usage
        cur = report["deduped"]
        report["delta"] = {
            k: cur[k] - base.get(k, 0)
            for k in ("comment_lines", "comment_bytes", "approx_tokens")
        }
    if args.json:
        print(json.dumps(report, indent=1, sort_keys=True))
    else:
        print(render(report, args.top))
    return 0
