#!/usr/bin/env python3
"""Deterministic gate for source applicability in a /discovery:research slice.

Reads the YAML front matter of <slice>/RESEARCH.md and of every
<slice>/RESEARCH-*.md sidecar (no recursion into sub-slices) and checks that
each claim's sources are graded for the version the claim is about: a source
written for an older version never passes as current evidence for a newer one.

Rules (each violation on stderr as <file>: claim <n>[: source <m>]: <reason>):
  R1 every claim has a parseable applies_to.
  R2 every source has published: YYYY, YYYY-MM or YYYY-MM-DD (a real date, not
     after today) or the literal undated.
  R3 every source has a parseable applies_to.
  R4 every source has standing: current or historical.
  R5 every source has role: primary or corroborator; each claim not a Gap has
     exactly one primary.
  R6 the stored standing matches the standing this script derives.
  R7 each claim's primary is current (stored and derived) and dated, unless
     the claim is a Gap.
  R8 an optional dated_by: names how published: was derived, and is never a
     serve-time header (Last-Modified, Date, ETag): a header records when the
     page was served, not when its content was published.
A Gap is a claim at confidence: MEDIUM or LOW. Gaps stay in the sidecar
header, so R5's count and R7 skip them; R1-R4 and R6 still grade them.

Exit 0 = every rule holds (status=pass)
Exit 1 = at least one violation (status=fail); includes an index evidence_use
         that differs from --expect-evidence-use
Exit 2 = ungradeable, FAIL CLOSED: missing slice dir, no RESEARCH.md, no
         sidecar, a sidecar with no or unterminated front matter or no claims:
         key (claims: [] is fine), a tab in a front-matter indent, a claims item
         that cannot be parsed, a key repeated within one claim or source, an
         evidence_use outside internal|publish (index or flag), an unreadable or
         non-UTF-8 file, or a usage error (status=ungradeable)

Usage:
  python3 check-source-applicability.py <slice-dir> [--expect-evidence-use internal|publish]
  python3 check-source-applicability.py --help
"""

from __future__ import annotations

import datetime
import fnmatch
import re
import sys
from pathlib import Path
from typing import Any

USAGE = (
    __doc__
    + """
applies_to grammar (claims and sources): version-independent, or
<product> <range> where <range> is <v>, <v>-<v> or <v>+ and <v> is dotted
integers. A shorter version is a prefix: 2.1 means every 2.1.x.

Derived standing is current iff both legs hold, else historical:
  coverage: the claim is version-independent, or the source names the same
            product (case-insensitive) and its range contains the claim's.
  date:     published is a date, or the source is an undated corroborator on a
            version-independent claim and the effective mode is not publish.
The effective mode is publish when the index or --expect-evidence-use says so.

Output (stdout, one line):
  status=pass evidence_use=<mode> claims=<n> sources=<n> historical=<n>
  status=fail violations=<n> evidence_use=<mode> claims=<n> sources=<n> historical=<n>
  status=ungradeable
"""
)

MODES = ("internal", "publish")
GAP_CONFIDENCE = ("MEDIUM", "LOW")
VERSION_INDEPENDENT = "version-independent"
APPLIES_TO = re.compile(r"^(.+?)\s+(\d+(?:\.\d+)*)(?:\s*-\s*(\d+(?:\.\d+)*)|(\+))?$")
DATE = re.compile(r"^(\d{4})(?:-(\d{2})(?:-(\d{2}))?)?$")
KEY = re.compile(r"^([A-Za-z_][\w-]*)\s*:(?:\s+(.*)|\s*)$")
SERVE_TIME = re.compile(
    r"^(?:http[ _-]*)?(?:last[ _-]*modified|date|headers?|etag)(?:[ _-]*headers?)?$",
    re.IGNORECASE,
)
SERVE_TIME_PART = re.compile(
    r"last[ _-]*modified|\betag\b|^http[ _-]"
    r"|\bdate[ _-]*headers?\b|\b(?:response|http)[ _-]+date\b|\bdate\s*:",
    re.IGNORECASE,
)
DASH = re.compile(r"^-(?:\s+(.*))?$")
INF = float("inf")


class UngradeableError(Exception):
    pass


Ungradeable = UngradeableError


def scalar(raw: str | None) -> str | None:
    """Unquote a YAML scalar; drop a trailing comment on a plain one."""
    if raw is None:
        return None
    text = raw.strip()
    if text[:1] in ("'", '"'):
        quote = text[0]
        out: list[str] = []
        i = 1
        while i < len(text):
            ch = text[i]
            if quote == '"' and ch == "\\" and i + 1 < len(text):
                out.append(text[i + 1])
                i += 2
                continue
            if ch == quote:
                if quote == "'" and text[i + 1 : i + 2] == "'":
                    out.append("'")
                    i += 2
                    continue
                return "".join(out)
            out.append(ch)
            i += 1
        return text
    text = re.split(r"\s#", text, maxsplit=1)[0].strip()
    return text or None


def read_text(path: Path) -> str:
    try:
        text = path.read_bytes().decode("utf-8")
    except (OSError, UnicodeDecodeError) as exc:
        raise Ungradeable(f"{path}: unreadable: {exc}") from exc
    return text.removeprefix("\ufeff")


def front_matter(path: Path, required: bool) -> list[str]:
    lines = read_text(path).splitlines()
    if not lines or lines[0].rstrip() != "---":
        if required:
            raise Ungradeable(f"{path}: no front matter")
        return []
    for end in range(1, len(lines)):
        if lines[end].rstrip() == "---":
            block = [line.rstrip() for line in lines[1:end]]
            for n, line in enumerate(block, start=2):
                if "\t" in line[: len(line) - len(line.lstrip())]:
                    raise Ungradeable(f"{path}: line {n}: tab in indentation")
            return block
    raise Ungradeable(f"{path}: unterminated front matter")


def indent(line: str) -> int:
    return len(line) - len(line.lstrip(" "))


def top_level(lines: list[str], key: str, where: str) -> tuple[int, str | None] | None:
    hits = [
        (i, m.group(2))
        for i, line in enumerate(lines)
        if indent(line) == 0 and (m := KEY.match(line)) and m.group(1) == key
    ]
    if len(hits) > 1:
        raise Ungradeable(f"{where}: duplicate top-level key {key}")
    return hits[0] if hits else None


def claims_block(lines: list[str], start: int) -> range:
    """The claims: key at start and every line of its block list."""
    for i in range(start + 1, len(lines)):
        body = lines[i].strip()
        if (
            body
            and not body.startswith("#")
            and indent(lines[i]) == 0
            and not DASH.match(body)
        ):
            return range(start, i)
    return range(start, len(lines))


def put(mapping: dict, key: str, value: str | None, where: str) -> None:
    if key in mapping:
        raise Ungradeable(f"{where}: duplicate key {key.rstrip(':')}")
    mapping[key] = value


class _ClaimsParser:
    def __init__(self, path: Path) -> None:
        self.path = path
        self.claims: list[dict[str, Any]] = []
        self.claim: dict[str, Any] | None = None
        self.source: dict[str, Any] | None = None
        self.claim_dash = self.claim_key = self.source_dash = self.source_key = -1
        self.in_sources = False

    def _handle_dash(self, line: str, ind: int, rest: str, where: str) -> None:
        key_col = len(line) - len(rest)
        item = KEY.match(rest)
        if self.claim is None or ind <= self.claim_dash:
            if self.claim is not None and ind != self.claim_dash:
                raise UngradeableError(f"{where}: claims item at an unexpected indent")
            if not item or item.group(1) != "claim":
                raise UngradeableError(
                    f"{where}: claims item does not start with claim:"
                )
            self.claim = {"claim": scalar(item.group(2)), "sources": []}
            self.claims.append(self.claim)
            self.claim_dash, self.claim_key = ind, key_col
            self.source, self.in_sources, self.source_dash = None, False, -1
            return
        if self.in_sources and (self.source is None or ind <= self.source_dash):
            if self.source is not None and ind != self.source_dash:
                raise UngradeableError(f"{where}: sources item at an unexpected indent")
            if not item or item.group(1) != "url":
                raise UngradeableError(
                    f"{where}: sources item does not start with url:"
                )
            self.source = {"url": scalar(item.group(2))}
            self.claim["sources"].append(self.source)
            self.source_dash, self.source_key = ind, key_col

    def _handle_key(self, body: str, ind: int, where: str) -> None:
        if self.claim is None:
            raise UngradeableError(f"{where}: content before the first claims item")
        item = KEY.match(body)
        if self.source is not None and ind > self.source_dash:
            if ind == self.source_key and item:
                put(self.source, item.group(1), scalar(item.group(2)), where)
            elif ind < self.source_key:
                raise UngradeableError(f"{where}: source key at an unexpected indent")
            return
        if ind > self.claim_key:
            return
        if ind < self.claim_key or not item:
            raise UngradeableError(f"{where}: claim key at an unexpected indent")
        key = item.group(1)
        self.source = None
        self.in_sources = key == "sources"
        if self.in_sources:
            put(self.claim, "sources:", None, where)
            self.source_dash = -1
            if scalar(item.group(2)) not in (None, "[]"):
                raise UngradeableError(f"{where}: sources: expected a block list")
        else:
            put(self.claim, key, scalar(item.group(2)), where)

    def feed(self, lines: list[str], start: int) -> list[dict[str, Any]]:
        for i in claims_block(lines, start)[1:]:
            line = lines[i]
            body = line.strip()
            if not body or body.startswith("#"):
                continue
            ind = indent(line)
            dash = DASH.match(body)
            where = f"{self.path}: front matter line {i + 1}"
            if dash:
                self._handle_dash(line, ind, dash.group(1) or "", where)
            else:
                self._handle_key(body, ind, where)
        return self.claims


def parse_claims(path: Path, lines: list[str]) -> list[dict[str, Any]]:
    found = top_level(lines, "claims", str(path))
    if found is None:
        raise UngradeableError(f"{path}: front matter has no claims: key")
    start, inline = found
    value = scalar(inline)
    if value == "[]":
        return []
    if value is not None:
        raise UngradeableError(f"{path}: claims: expected a block list, got {value}")
    return _ClaimsParser(path).feed(lines, start)


def version(text: str) -> tuple[int, ...]:
    return tuple(int(part) for part in text.split("."))


def pad(v: tuple[int, ...], width: int, fill: float) -> tuple[float, ...]:
    return v + (fill,) * (width - len(v))


def applies_to(value: str | None) -> tuple | None:
    """None when unparsable, "vi" for version-independent, else a range."""
    if value is None:
        return None
    value = value.strip()
    if value == VERSION_INDEPENDENT:
        return ("vi",)
    m = APPLIES_TO.match(value)
    if not m:
        return None
    product = " ".join(m.group(1).split()).casefold()
    low = version(m.group(2))
    high = version(m.group(3)) if m.group(3) else None if m.group(4) else low
    if high is not None:
        width = max(len(low), len(high)) + 1
        if pad(low, width, 0) > pad(high, width, INF):
            return None
    return ("range", product, low, high)


def covers(src: tuple, claim: tuple) -> bool:
    if claim[0] == "vi":
        return True
    if src[0] == "vi" or src[1] != claim[1]:
        return False
    parts = [v for v in (src[2], src[3], claim[2], claim[3]) if v is not None]
    width = max(len(v) for v in parts) + 1
    return pad(src[2], width, 0) <= pad(claim[2], width, 0) and pad(
        claim[3] or (), width, INF
    ) <= pad(src[3] or (), width, INF)


def published(value: str | None, today: datetime.date) -> str | None:
    """'dated', 'undated', or None when missing, invalid or in the future."""
    if value == "undated":
        return "undated"
    m = DATE.match(value or "")
    if not m:
        return None
    year, month, day = (int(g) if g else None for g in m.groups())
    try:
        first = datetime.date(year, month or 1, day or 1)
    except ValueError:
        return None
    return "dated" if first <= today else None


def mode_value(raw: str | None, where: str) -> str:
    if raw not in MODES:
        raise Ungradeable(
            f"{where}: evidence_use must be internal or publish, got {raw}"
        )
    return raw


def _check_dated_by(src: dict[str, Any], at: str) -> list[str]:
    if "dated_by" not in src:
        return []
    method = src["dated_by"]
    if method is None or not method.strip():
        return [f"{at}: dated_by is empty"]
    if SERVE_TIME.match(method.strip()) or SERVE_TIME_PART.search(method):
        return [
            f"{at}: dated_by {method} is a serve-time header, not a publication date"
        ]
    return []


def _grade_source(
    src: dict[str, Any],
    claim: dict[str, Any],
    at: str,
    mode: str,
    today: datetime.date,
) -> tuple[list[str], bool]:
    violations: list[str] = []
    claim_at = applies_to(claim.get("applies_to"))
    is_gap = claim.get("confidence") in GAP_CONFIDENCE
    role, stored = src.get("role"), src.get("standing")
    date = published(src.get("published"), today)
    src_at = applies_to(src.get("applies_to"))
    if date is None:
        violations.append(
            f"{at}: published missing, invalid or in the future: {src.get('published')}"
        )
    if src_at is None:
        violations.append(
            f"{at}: applies_to missing or unparsable: {src.get('applies_to')}"
        )
    violations.extend(_check_dated_by(src, at))
    if stored not in ("current", "historical"):
        violations.append(f"{at}: standing must be current or historical: {stored}")
    if role not in ("primary", "corroborator"):
        violations.append(f"{at}: role must be primary or corroborator: {role}")

    derived = None
    if claim_at is not None and src_at is not None and date is not None:
        dated_ok = date == "dated" or (
            claim_at[0] == "vi" and role == "corroborator" and mode != "publish"
        )
        derived = "current" if (covers(src_at, claim_at) and dated_ok) else "historical"
        if stored in ("current", "historical") and stored != derived:
            violations.append(
                f"{at}: standing is {stored} but derives {derived} "
                f"(source {src.get('applies_to')}, published {src.get('published')}, "
                f"claim {claim.get('applies_to')}, evidence_use {mode})"
            )
    is_historical = (derived or stored) == "historical"
    if role == "primary" and not is_gap:
        if date != "dated":
            violations.append(f"{at}: primary source must be dated")
        elif "historical" in (stored, derived):
            violations.append(f"{at}: primary source must be current")
    return violations, is_historical


def _grade_claim(
    claim: dict[str, Any], here: str, mode: str, today: datetime.date
) -> tuple[list[str], int]:
    violations: list[str] = []
    if applies_to(claim.get("applies_to")) is None:
        violations.append(
            f"{here}: applies_to missing or unparsable: {claim.get('applies_to')}"
        )
    is_gap = claim.get("confidence") in GAP_CONFIDENCE
    primaries = sum(s.get("role") == "primary" for s in claim["sources"])
    if not is_gap and primaries != 1:
        violations.append(
            f"{here}: expected exactly one primary source, found {primaries}"
        )
    n_historical = 0
    for s_no, src in enumerate(claim["sources"], start=1):
        src_violations, hist = _grade_source(
            src, claim, f"{here}: source {s_no}", mode, today
        )
        violations.extend(src_violations)
        n_historical += hist
    return violations, n_historical


def sidecars_in(directory: Path, stem: str) -> list[Path]:
    return sorted(
        p
        for p in directory.iterdir()
        if fnmatch.fnmatchcase(p.name, f"{stem}-*.md") and p.is_file()
    )


def slice_files(
    slice_dir: Path, stem: str, *, sidecar_required: bool = True
) -> tuple[Path, list[Path]]:
    """The slice's index and its own sidecars; Ungradeable when one is missing."""
    if not slice_dir.is_dir():
        raise UngradeableError(f"slice directory not found: {slice_dir}")
    index = slice_dir / f"{stem}.md"
    if not index.is_file():
        raise UngradeableError(f"no index: {index}")
    sidecars = sidecars_in(slice_dir, stem)
    if not sidecars and sidecar_required:
        raise UngradeableError(f"no {stem}-*.md sidecar in {slice_dir}")
    return index, sidecars


def verdict(violations: list[str], counts: str) -> tuple[int, str]:
    for line in violations:
        print(line, file=sys.stderr)
    if violations:
        return 1, f"status=fail violations={len(violations)} {counts}"
    return 0, f"status=pass {counts}"


def grade(slice_dir: Path, expected: str | None) -> tuple[int, str]:
    index, sidecars = slice_files(slice_dir, "RESEARCH")

    violations: list[str] = []
    index_lines = front_matter(index, required=False)
    found = top_level(index_lines, "evidence_use", str(index))
    recorded = "internal" if found is None else mode_value(scalar(found[1]), str(index))
    if expected is not None and expected != recorded:
        violations.append(
            f"{index}: evidence_use: index records {recorded}, caller expects {expected}"
        )
    mode = "publish" if "publish" in (recorded, expected) else "internal"

    today = datetime.datetime.now(tz=datetime.timezone.utc).date()
    n_claims = n_sources = n_historical = 0
    for sidecar in sidecars:
        claims = parse_claims(sidecar, front_matter(sidecar, required=True))
        for c_no, claim in enumerate(claims, start=1):
            n_claims += 1
            c_violations, c_hist = _grade_claim(
                claim, f"{sidecar}: claim {c_no}", mode, today
            )
            violations.extend(c_violations)
            n_sources += len(claim["sources"])
            n_historical += c_hist

    counts = f"evidence_use={mode} claims={n_claims} sources={n_sources} historical={n_historical}"
    return verdict(violations, counts)


def main(argv: list[str]) -> int:
    slice_arg: str | None = None
    expected: str | None = None
    args = argv[1:]
    try:
        i = 0
        while i < len(args):
            arg = args[i]
            if arg in ("--help", "-h"):
                print(USAGE, end="")
                return 0
            if arg == "--expect-evidence-use":
                if i + 1 >= len(args):
                    raise Ungradeable("--expect-evidence-use needs a value")
                expected = mode_value(args[i + 1], "--expect-evidence-use")
                i += 2
                continue
            if arg.startswith("-"):
                raise Ungradeable(f"unknown argument: {arg}")
            if slice_arg is not None:
                raise Ungradeable(
                    f"expected exactly one slice directory, got a second: {arg}"
                )
            slice_arg = arg
            i += 1
        if slice_arg is None:
            raise Ungradeable("a slice directory is required")
        code, summary = grade(Path(slice_arg), expected)
    except Ungradeable as exc:
        print(f"error: {exc}", file=sys.stderr)
        print("status=ungradeable")
        return 2
    print(summary)
    return code


if __name__ == "__main__":
    sys.exit(main(sys.argv))
