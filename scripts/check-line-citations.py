#!/usr/bin/env python3
"""Fail on a markdown `path:N` or `path:N-M` citation past the end of the cited file.

A citation such as `docs/foo.md:269-271` goes stale when the cited file
shrinks. Review bots flag the mechanical case, a line number past the end of
the file, again and again; this gate catches it before review does.

WHAT FIRES. In a tracked markdown file, a token `PATH:SPEC` where SPEC is one or
more comma-separated `N` or `N-M` line numbers, PATH resolves to a tracked file
(relative to the repository root or to the citing file's directory), and some
cited number exceeds that file's line count. When PATH resolves against both
bases, the citation fires only when it is past the end of every candidate.

WHAT STAYS QUIET, by construction:

  * a PATH that resolves to no tracked file: a missing file is another check's
    job, and a bare basename (`ci.yml:2639`), a time (`10:30`) or a host and
    port (`localhost:8080`) resolves to nothing;
  * a URL (`https://host:8080/x.md:12`) and an external-repository citation
    (`owner/repo:path.md:12`), because a token preceded by `:` or `/` is part
    of something larger and is never matched from its middle;
  * a citation inside a fenced code block: fences hold sample output and
    illustrative rows (`path/to/file.cs:42`), not claims about this tree;
  * a point-in-time record (a `docs/upstream/` decision record, a CHANGELOG or
    a `.changes/` fragment): it cites the tree as it was when written, and
    rewriting its line numbers later would falsify the record;
  * a recorded eval sample (a `samples/` folder under a plugin's `evals/`):
    it is a model's answer about a fixture repository, not about this tree;
  * whether the cited line still says what the citation claims: semantic drift
    is not mechanical, and is left to review.

The scan covers every tracked markdown file, not only a pull request's changed
files, because the usual way a citation goes stale is a change to the CITED
file that never touches the citing one.

THE RATCHET. Docs never cite by bare line number
(docs/contracts/upstream-drift/README.md). Each tracked `docs/**/*.md` file not
matched by scripts/line-citation-exempt.txt may hold at most its row's count
in scripts/line-citation-baseline.txt of lines outside fences carrying a bare
citation: `path.ext:N` (also `N-M` and `N,M`) or a backticked `:N` hint, URLs
removed first. It counts only a citation into a tracked file of this
repository: the path resolves against the root, the doc's directory, the
directories above a file the doc already cited, or as a unique repository-path
suffix, so a made-up example path or an upstream file stays quiet. A hint
continues the last `path.ext:N` or backticked path with a `/` before it and
counts only when that path resolved. A file over its row, or with none, fails.
The list only shrinks:
a row above its file's count, or for a file gone, fails until lowered or
removed.

Usage:

    scripts/check-line-citations.py

Exit codes: 0 clean, 1 at least one citation past the end or ratchet finding,
2 could not run.
"""

from __future__ import annotations

import posixpath
import re
import shutil
import subprocess
import sys
from fnmatch import fnmatchcase
from functools import lru_cache
from pathlib import Path

# `from __future__ import annotations` needs Python 3.7:
# https://docs.python.org/3/library/__future__.html
MIN_PYTHON = (3, 7)

REPO_ROOT = Path(__file__).resolve().parent.parent

CITATION = re.compile(
    r"(?<![\w./@:~-])"
    r"(?P<path>[\w.@-]+(?:/[\w.@-]+)*)"
    r":(?P<spec>\d+(?:-\d+)?(?:,\d+(?:-\d+)?)*)"
    r"(?![\w.:/-]*\w)"
)

CITATION_HINT = re.compile(r":\d")

FENCE = re.compile(r"^(?:\s*>)*\s*(?:(?:[-*+]|\d+[.)])\s+)?(`{3,}|~{3,})")

LINE_SPEC = r":\d+(?:-\d+)?(?:,\d+(?:-\d+)?)*"
PATH_WITH_EXT = r"[\w.@/-]*\.[A-Za-z][A-Za-z0-9]*"
BARE_CITATION = re.compile(
    rf"(?P<hint>`{LINE_SPEC}`)"
    rf"|`(?P<named>{PATH_WITH_EXT})`"
    rf"|(?<![\w./@:~-])(?P<path>{PATH_WITH_EXT}){LINE_SPEC}(?![\w.:/-]*\w)"
)
URL = re.compile(r"https?://[^\s<>()\[\]`]*")
RATCHET_BASELINE = "scripts/line-citation-baseline.txt"
RATCHET_EXEMPT = "scripts/line-citation-exempt.txt"

RECORD_PREFIXES = ("docs/upstream/", ".changes/")
RECORD_NAMES = frozenset({"CHANGELOG.md"})


def is_record(path: str) -> bool:
    if path.startswith("plugins/") and "/evals/" in path and "/samples/" in path:
        return True
    return path.startswith(RECORD_PREFIXES) or Path(path).name in RECORD_NAMES


@lru_cache(maxsize=None)  # noqa: UP033  # MIN_PYTHON = (3, 7); functools.cache requires 3.9+
def line_count(path: Path) -> int:
    data = path.read_bytes()
    return data.count(b"\n") + (0 if not data or data.endswith(b"\n") else 1)


def candidates(cited: str, citing: Path, tracked: set) -> list:
    out = []
    for base in (REPO_ROOT, (REPO_ROOT / citing).parent):
        target = (base / cited).resolve()
        try:
            rel = target.relative_to(REPO_ROOT).as_posix()
        except ValueError:
            continue
        if rel in tracked and target not in out:
            out.append(target)
    return out


def prose_lines(citing: Path):
    fence = ""
    text = (REPO_ROOT / citing).read_text(encoding="utf-8", errors="replace")
    for lineno, line in enumerate(text.splitlines(), 1):
        opener = FENCE.match(line)
        if opener:
            run = opener[1]
            if not fence:
                fence = run
            elif (
                run[0] == fence[0]
                and len(run) >= len(fence)
                and not line[opener.end() :].strip()
            ):
                fence = ""
            continue
        if not fence:
            yield lineno, line


def scan(citing: Path, tracked: set) -> list:
    findings = []
    for lineno, line in prose_lines(citing):
        if not CITATION_HINT.search(line):
            continue
        for match in CITATION.finditer(line):
            targets = candidates(match["path"], citing, tracked)
            if not targets:
                continue
            highest = max(int(n) for n in re.split(r"[-,]", match["spec"]))
            best = max(targets, key=line_count)
            longest = line_count(best)
            if highest > longest:
                findings.append(
                    f"{citing.as_posix()}:{lineno}: `{match[0]}` cites line {highest}, "
                    f"but {best.relative_to(REPO_ROOT).as_posix()} has {longest} lines"
                )
    return findings


def read_rows(rel: str) -> list:
    path = REPO_ROOT / rel
    if not path.is_file():
        return []
    rows = []
    for raw in path.read_text(encoding="utf-8").splitlines():
        body, _, note = raw.partition("#")
        if body.strip():
            rows.append((raw, body.split(), note.strip()))
    return rows


@lru_cache(maxsize=None)  # noqa: UP033  # MIN_PYTHON = (3, 7); functools.cache requires 3.9+
def suffix_owners(tracked: frozenset) -> dict:
    owners = {}
    for rel in tracked:
        parts = rel.split("/")
        for start in range(1, len(parts)):
            suffix = "/".join(parts[start:])
            owners[suffix] = "" if suffix in owners else rel
    return owners


def resolve(cited: str, bases: list, tracked: frozenset) -> str:
    if cited.startswith("/"):
        return ""
    for base in bases:
        target = posixpath.normpath(posixpath.join(base, cited))
        if target in tracked:
            return target
    return suffix_owners(tracked).get(cited, "")


def ancestors(path: str) -> list:
    out = []
    while path:
        path = posixpath.dirname(path)
        out.append(path)
    return out


def bare_citations(doc: str, tracked: frozenset) -> list:
    hits = []
    bases = ["", posixpath.dirname(doc)]
    continued = False
    for lineno, line in prose_lines(Path(doc)):
        cited = ""
        for match in BARE_CITATION.finditer(URL.sub("", line)):
            if match["hint"]:
                if continued and not cited:
                    cited = match[0]
                continue
            if match["named"] and "/" not in match["named"]:
                continue
            target = resolve(match["named"] or match["path"], bases, tracked)
            continued = bool(target)
            if target:
                bases.extend(a for a in ancestors(target) if a not in bases)
                if match["path"] and not cited:
                    cited = match[0]
        if cited:
            hits.append((lineno, cited))
    return hits


def _load_ratchet_config() -> tuple[list[str], dict[str, int], list[str]]:
    findings = []
    exempt = []
    for raw, fields, reason in read_rows(RATCHET_EXEMPT):
        if len(fields) != 1 or not reason:
            findings.append(
                f"{RATCHET_EXEMPT}: malformed entry, want `<glob>  # <reason>`: {raw}"
            )
        else:
            exempt.append(fields[0])
    ceilings: dict[str, int] = {}
    for raw, fields, _ in read_rows(RATCHET_BASELINE):
        if len(fields) != 2 or not re.fullmatch(r"[1-9][0-9]*", fields[1]):
            findings.append(
                f"{RATCHET_BASELINE}: malformed row, want `<path> <count>`: {raw}"
            )
        else:
            ceilings[fields[0]] = int(fields[1])
    return exempt, ceilings, findings


def ratchet(tracked: frozenset) -> list:
    exempt, ceilings, findings = _load_ratchet_config()

    docs = sorted(p for p in tracked if p.startswith("docs/") and p.endswith(".md"))
    findings.extend(
        f"{RATCHET_EXEMPT}: stale entry {glob}: it matches no tracked docs file; remove it"
        for glob in exempt
        if not any(fnmatchcase(p, glob) for p in docs)
    )
    counts = {}
    for path in docs:
        if any(fnmatchcase(path, glob) for glob in exempt):
            continue
        hits = bare_citations(path, tracked)
        if not hits:
            continue
        counts[path] = len(hits)
        allowed = ceilings.get(path, 0)
        if len(hits) <= allowed:
            continue
        for lineno, cited in hits:
            findings.append(
                f"{path}:{lineno}: bare line citation `{cited}`; cite it as "
                "docs/contracts/upstream-drift/README.md says (a commit-pinned permalink, "
                "a /plugin:skill invocation or a heading-anchor link)"
            )
        findings.append(
            f"{path}: {len(hits)} line(s) carry a bare line citation, over its ceiling "
            f"of {allowed} in {RATCHET_BASELINE}"
        )
    for path, allowed in ceilings.items():
        count = counts.get(path, 0)
        if count == 0:
            findings.append(
                f"{RATCHET_BASELINE}: stale row for {path}: it carries no bare line "
                "citation now, or is gone or exempt; remove the row"
            )
        elif count < allowed:
            findings.append(
                f"{RATCHET_BASELINE}: stale row for {path}: {count} line(s) carry a bare "
                f"line citation, not {allowed}; lower the row to {count}"
            )
    return findings


def main() -> int:
    git_bin = shutil.which("git") or "git"
    try:
        listed = subprocess.run(  # noqa: S603  # fixed git ls-files against REPO_ROOT
            [git_bin, "-C", str(REPO_ROOT), "ls-files", "-z"],
            check=True,
            capture_output=True,
        ).stdout.decode("utf-8")
    except (OSError, subprocess.CalledProcessError) as exc:
        print(
            f"check-line-citations: cannot list tracked files: {exc}", file=sys.stderr
        )
        return 2
    tracked = {p for p in listed.split("\0") if p and (REPO_ROOT / p).is_file()}
    files = sorted(Path(p) for p in tracked if p.endswith(".md") and not is_record(p))
    findings = [f for path in files for f in scan(path, tracked)]
    ratchet_findings = ratchet(frozenset(tracked))
    for finding in findings + ratchet_findings:
        print(finding)
    if findings:
        print(
            f"check-line-citations: {len(findings)} citation(s) past the end of the cited file; "
            "update the line numbers or drop them.",
            file=sys.stderr,
        )
    if ratchet_findings:
        print(
            f"check-line-citations: {len(ratchet_findings)} bare line citation ratchet finding(s); "
            f"see {RATCHET_BASELINE}.",
            file=sys.stderr,
        )
    return 1 if findings or ratchet_findings else 0


if __name__ == "__main__":
    sys.exit(main())
