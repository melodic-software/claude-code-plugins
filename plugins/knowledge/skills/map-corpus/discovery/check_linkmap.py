#!/usr/bin/env python3
"""Link-map gate: classification coverage, provenance, and bounds for one slice.

Diffs the agent-authored link map against every script-produced discovery
output plus the seed list. See link-map-format.md for the contract.

Fail-loud discipline: anything unparsable or unrecognized is a non-zero exit
naming the input — never a silent skip. A clean run prints what it exercised.

Exit codes:
  0  all checks passed
  1  one or more named check failures (incl. a bounds breach)
  2  unusable input
  3  internal gate bug

Stdlib only. Python 3.9+.
"""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path
from typing import Any, NoReturn

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
sys.path.insert(0, str(HERE.parent / "lib"))
from gate_common import Failures, is_int, reject_duplicate_keys  # noqa: E402  (shared gate primitives)
from parse_discovery import normalize_url  # noqa: E402  (URL identity has ONE owner)

LINKMAP_SCHEMA = "link-map/v1"
DISCOVERY_SCHEMA = "discovery-output/v1"
CLASSIFICATIONS = ("in-corpus", "companion", "referenced-external", "ignore")
DISCOVERY_RUNGS = ("llms-txt", "sitemap-xml", "sitemap-md", "repo-tree")
ROW_RUNGS = ("seed", *DISCOVERY_RUNGS)

LINKMAP_KEYS = {"schema", "topic", "seeds", "bounds", "rows"}
ROW_KEYS = {"url", "rungs", "classification", "reason"}
BOUNDS_KEYS = {"max_resources", "notes"}
DISCOVERY_KEYS = {"schema", "rung", "snapshot", "base_url", "url_count", "urls"}
REPOSITORY_KEYS = {"forge", "owner", "repo", "ref", "seed_url", "include", "exclude"}


def fail(code: int, message: str) -> NoReturn:
    sys.stderr.write(f"check_linkmap: ERROR: {message}\n")
    sys.exit(code)


def is_nonempty_string_list(value) -> bool:
    return (
        isinstance(value, list)
        and bool(value)
        and all(isinstance(item, str) and item for item in value)
    )


def load_json(path: str, what: str):
    try:
        with Path(path).open("rb") as fh:
            raw = fh.read()
    except OSError as exc:
        fail(2, f"cannot read {what} {path!r}: {exc}")
    try:
        return json.loads(raw, object_pairs_hook=reject_duplicate_keys)
    except ValueError as exc:
        fail(2, f"{what} {path!r} is not parseable JSON: {exc}.")


def check_repository(path: str, repository, seeds: list) -> None:
    """A repo-tree output's repository record; its seed must be a declared seed."""
    if not isinstance(repository, dict) or set(repository) != REPOSITORY_KEYS:
        fail(
            2,
            f"discovery output {path!r} 'repository' is not an object with "
            f"exactly the keys {sorted(REPOSITORY_KEYS)}.",
        )
    seed_url = repository["seed_url"]
    if not isinstance(seed_url, str) or normalize_url(seed_url) != seed_url:
        fail(
            2,
            f"discovery output {path!r} repository.seed_url {seed_url!r} is not normalized.",
        )
    if seed_url not in seeds:
        fail(
            2,
            f"discovery output {path!r} enumerates repository seed "
            f"{seed_url!r}, which the link map does not declare in 'seeds'.",
        )


def check_discovery_output(path: str, doc, seeds: list) -> tuple:
    """Returns (rung, set-of-urls); anything unrecognized is exit 2."""
    if not isinstance(doc, dict):
        fail(2, f"discovery output {path!r} root is not a JSON object.")
    expected = DISCOVERY_KEYS | (
        {"repository"} if doc.get("rung") == "repo-tree" else set()
    )
    d_unknown = set(doc) - expected
    if d_unknown:
        fail(2, f"discovery output {path!r} has unknown keys {sorted(d_unknown)}.")
    d_missing = expected - set(doc)
    if d_missing:
        fail(2, f"discovery output {path!r} missing keys {sorted(d_missing)}.")
    if doc["schema"] != DISCOVERY_SCHEMA:
        fail(
            2,
            f"discovery output {path!r} schema is {doc['schema']!r}; "
            f"expected {DISCOVERY_SCHEMA!r}.",
        )
    rung = doc["rung"]
    if rung not in DISCOVERY_RUNGS:
        fail(
            2,
            f"discovery output {path!r} rung {rung!r} is not one of "
            f"{list(DISCOVERY_RUNGS)}.",
        )
    if rung == "repo-tree":
        check_repository(path, doc["repository"], seeds)
    urls = doc["urls"]
    if not is_nonempty_string_list(urls):
        fail(2, f"discovery output {path!r} 'urls' is not a non-empty list of strings.")
    if doc["url_count"] != len(urls):
        fail(
            2,
            f"discovery output {path!r} url_count {doc['url_count']!r} "
            f"!= len(urls) {len(urls)}; internally inconsistent.",
        )
    return rung, set(urls)


def _validate_linkmap_seeds(seeds: Any) -> list[str]:
    if not is_nonempty_string_list(seeds):
        fail(2, "link map 'seeds' is not a non-empty list of strings.")
    for seed in seeds:
        normalized_seed = normalize_url(seed)
        if normalized_seed is None:
            fail(2, f"seed {seed!r} is not a normalizable http(s) URL.")
        if normalized_seed != seed:
            fail(
                2,
                f"seed {seed!r} is not in normalized form "
                f"(expected {normalized_seed!r}); run seeds through "
                f"parse_discovery.py --normalize-url so one resource "
                f"cannot enter the map under two spellings.",
            )
    return seeds


def _validate_linkmap_header(
    linkmap: Any,
) -> tuple[list[str], int, list[Any]]:
    if not isinstance(linkmap, dict):
        fail(2, f"link map root is a {type(linkmap).__name__}, not a JSON object.")
    unknown = set(linkmap) - LINKMAP_KEYS
    if unknown:
        fail(2, f"link map has unknown top-level keys {sorted(unknown)}.")
    missing = LINKMAP_KEYS - set(linkmap) - {"topic"}
    if missing:
        fail(2, f"link map missing required keys {sorted(missing)}.")
    if linkmap["schema"] != LINKMAP_SCHEMA:
        fail(
            2,
            f"link map schema is {linkmap['schema']!r}; this gate checks "
            f"{LINKMAP_SCHEMA!r} only.",
        )

    seeds = _validate_linkmap_seeds(linkmap["seeds"])

    bounds = linkmap["bounds"]
    if not isinstance(bounds, dict):
        fail(2, "link map 'bounds' is not an object.")
    b_unknown = set(bounds) - BOUNDS_KEYS
    if b_unknown:
        fail(2, f"link map bounds has unknown keys {sorted(b_unknown)}.")
    max_resources = bounds.get("max_resources")
    if not is_int(max_resources) or max_resources < 1:
        fail(
            2,
            f"bounds.max_resources {max_resources!r} is not a positive "
            f"integer; bounds must be declared before approval.",
        )

    rows = linkmap["rows"]
    if not isinstance(rows, list) or not rows:
        fail(2, "link map 'rows' is not a non-empty list.")
    return seeds, max_resources, rows


def _check_linkmap_row(
    index: int,
    row: Any,
    rungs_by_url: dict[str, set[str]],
    seen: dict[str, int],
    failures: Failures,
) -> str | None:
    label = f"row[{index}]"
    if not isinstance(row, dict):
        failures.add(f"{label}: not a JSON object.")
        return None
    r_unknown = set(row) - ROW_KEYS
    if r_unknown:
        failures.add(f"{label}: unknown keys {sorted(r_unknown)}.")
        return None
    r_missing = ROW_KEYS - set(row)
    if r_missing:
        failures.add(f"{label}: missing keys {sorted(r_missing)}.")
        return None
    url = row["url"]
    if not isinstance(url, str) or not url:
        failures.add(f"{label}: url is not a non-empty string.")
        return None
    label = f"row[{index}] ({url!r})"
    normalized = normalize_url(url)
    if normalized != url:
        failures.add(
            f"{label}: url is not in normalized form (expected "
            f"{normalized!r}); one resource must not "
            f"appear under two spellings."
        )
        return None
    if url in seen:
        failures.add(
            f"{label}: duplicate url (first at row[{seen[url]}]); "
            f"classification is ambiguous."
        )
        return None
    seen[url] = index
    return _check_linkmap_row_fields(label, url, row, rungs_by_url, failures)


def _check_linkmap_row_fields(
    label: str,
    url: str,
    row: dict[str, Any],
    rungs_by_url: dict[str, set[str]],
    failures: Failures,
) -> str | None:
    if row["classification"] not in CLASSIFICATIONS:
        failures.add(
            f"{label}: classification {row['classification']!r} "
            f"is not one of {list(CLASSIFICATIONS)}."
        )
        return None
    if not (isinstance(row["reason"], str) and row["reason"].strip()):
        failures.add(f"{label}: reason is empty; every classification must be argued.")
        return None
    rungs = row["rungs"]
    if (
        not isinstance(rungs, list)
        or not rungs
        or not all(r in ROW_RUNGS for r in rungs)
        or len(set(rungs)) != len(rungs)
    ):
        failures.add(
            f"{label}: rungs {rungs!r} is not a non-empty "
            f"duplicate-free subset of {list(ROW_RUNGS)}."
        )
        return None
    if url not in rungs_by_url:
        failures.add(
            f"{label}: url appears in no discovery output and is "
            f"not a seed -- a phantom row."
        )
        return None
    if set(rungs) != rungs_by_url[url]:
        failures.add(
            f"{label}: rungs {sorted(rungs)} != actual provenance "
            f"{sorted(rungs_by_url[url])}."
        )
        return None
    return str(row["classification"])


def main(argv=None) -> int:
    parser = argparse.ArgumentParser(
        prog="check_linkmap.py",
        description="Gate a link map against discovery outputs and seeds.",
    )
    parser.add_argument("--linkmap", required=True)
    parser.add_argument(
        "--discovery",
        action="append",
        default=[],
        help="discovery-output JSON path (repeatable)",
    )
    args = parser.parse_args(argv)

    if not args.discovery:
        fail(
            2,
            "at least one --discovery output is required: a link map with "
            "no discovery basis cannot demonstrate coverage. Three cases "
            "land here: (1) an origin seed resolved neither llms.txt nor "
            "a sitemap -- stop loudly (rung 3 is deferred, user-reserved); "
            "(2) a repository seed whose tree listing was not parsed -- run "
            "parse_discovery.py --rung repo-tree and pass its output; "
            "(3) a corpus of resource seeds only -- outside gate scope "
            "(see link-map-format.md); route those URLs to direct "
            "docpage-digest runs instead.",
        )

    linkmap = load_json(args.linkmap, "link map")
    seeds, max_resources, rows = _validate_linkmap_header(linkmap)

    rungs_by_url: dict[str, set[str]] = {seed: {"seed"} for seed in seeds}
    discovery_counts: dict[str, tuple[str, int]] = {}
    for path in args.discovery:
        rung, urls = check_discovery_output(
            path, load_json(path, "discovery output"), seeds
        )
        discovery_counts[path] = (rung, len(urls))
        for url in urls:
            rungs_by_url.setdefault(url, set()).add(rung)

    failures = Failures("check_linkmap")
    seen: dict[str, int] = {}
    tally = dict.fromkeys(CLASSIFICATIONS, 0)
    for index, row in enumerate(rows):
        classification = _check_linkmap_row(index, row, rungs_by_url, seen, failures)
        if classification is not None:
            tally[classification] += 1

    unclassified = [u for u in rungs_by_url if u not in seen]
    if unclassified:
        failures.add(
            f"{len(unclassified)} discovered/seed URL(s) have no "
            f"link-map row (unclassified): "
            f"{', '.join(sorted(unclassified))}."
        )

    if tally["in-corpus"] > max_resources:
        failures.add(
            f"BOUNDS BREACH: {tally['in-corpus']} in-corpus rows "
            f"exceed declared max_resources {max_resources}; the run "
            f"must stop and re-ask the user, not proceed."
        )

    if failures.items:
        print(
            f"check_linkmap: FAILED -- {len(failures.items)} failure(s) "
            f"across {len(rows)} row(s) / {len(rungs_by_url)} discovered URL(s)."
        )
        return 1

    discovery_desc = ", ".join(
        f"{path!r} ({rung}: {count} urls)"
        for path, (rung, count) in discovery_counts.items()
    )
    print(
        "check_linkmap: PASS -- exercised: link map "
        f"{args.linkmap!r} ({len(rows)} rows), discovery outputs "
        f"{discovery_desc}, {len(seeds)} seed(s); checked both directions "
        f"(row->provenance, discovered->classified), rung sets exact, "
        f"classifications+reasons present, bounds "
        f"(in-corpus {tally['in-corpus']} <= max_resources {max_resources}). "
        f"Tally: {tally['in-corpus']} in-corpus, {tally['companion']} "
        f"companion, {tally['referenced-external']} referenced-external, "
        f"{tally['ignore']} ignore. Nothing outside the listed files and "
        f"fields was checked."
    )
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except Exception as exc:
        sys.stderr.write(
            f"check_linkmap: ERROR: internal failure {type(exc).__name__}: "
            f"{exc}. This is a gate bug; the run is NOT clean.\n"
        )
        sys.exit(3)
