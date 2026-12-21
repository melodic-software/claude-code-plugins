#!/usr/bin/env python3
"""Check that a line naming a claim cites it, keeps its label and, in a sidecar, quotes it.

Reads the claims: list in the front matter of every <slice>/RESEARCH-*.md
sidecar (no recursion into sub-slices), with check-source-applicability.py's
parser, and collects each claim's id: and confidence:. A claim at
HIGH (single source), MEDIUM or LOW is a labeled claim. Then it reads every
line of <slice>/RESEARCH.md and of each sidecar, outside a sidecar's claims:
block, and finds each labeled claim's ID on it. The line must carry that
claim's confidence label verbatim. A summary line, a Settled or handoff
bullet, a table row and a sidecar abstract are each one line here, so a
restatement that dropped its label is caught wherever it sits. A plain HIGH
claim needs no label, and a claim with no id: is not looked for.

A line of RESEARCH.md that names any claim's ID must not also carry a sweep
word (every, all, none, only, any case): the index points at claims, and a
sweep word on a pointer line widens the claim it names.

A sidecar line that names a claim's ID, outside the claims: block, must quote
that claim's text verbatim, in one form: the ID, its label in parentheses when
the line puts it there, a colon, and the claim: text in double quotes, as in
M1 (HIGH (single source)): "<claim>". The quote must match the claim: value
byte for byte, so a sidecar line that drops a condition or turns "prefer" into
a rule fails here, though it carries no sweep word and keeps its label. A
quote in that form on any line read, index included, must match its claim. A
header line whose value is a quoted YAML scalar is read as its unquoted value,
so a sidecar abstract can carry a quote. Words inside a matching quote are the
claim's own: they neither cite an ID nor count as a sweep word.

A sidecar that declares a claim with an id: must quote one of its own claims,
in that form, in its abstract: an abstract that names no ID escapes every
rule above. The index mirrors each such abstract on one body line,
- <section>: <abstract>, where <section> is the sidecar's filename between
RESEARCH- and .md, and on at least one line with that prefix the text after it
must equal the sidecar's unquoted abstract: value byte for byte. A table row or a lead-in that names
no ID is not graded here: the verifier grades it.

Lines under a heading that names the fetch log are skipped, down to the next
heading at the same or a higher level: the fetch log keys its rows by claim
and restates nothing.

--sub-slice <dir>, repeatable, is for a slice-root synthesis that cites its
sub-slices' claims by ID. The claims declared in each named sub-slice's
sidecars (again no recursion) join the root's own, so a root line that points
at a sub-slice claim must carry that claim's label, and a root index line that
names one must carry no sweep word. Only the root's RESEARCH.md and the root's
own sidecars are read for lines; each sub-slice was graded on its own before
synthesis. With --sub-slice the root needs no sidecar of its own, and each
named sub-slice must hold at least one.

Each sub-slice's IDs are namespaced by its directory name, since its
researcher numbered them without seeing the others: two sub-slices may each
declare X1. A root line may cite <sub-slice name>/X1, graded against that one
sub-slice's claim, or the bare X1, which names every claim declaring it, so
the line must carry each one's label and a quote of it may quote any of them.
An ID declared twice in one sub-slice, or declared in a sub-slice and the
root, stays ungradeable like any duplicate, as do two sub-slices that share a
directory name.

Rule: skills/research/context/artifact-shape.md, "Restatements cite; they do
not restate". The researcher runs this check before hand-back and fixes every
line it reports; the research parent re-runs it in the acceptance gate.

Exit 0 = every line naming a labeled claim carries its label, no index line
         naming a claim carries a sweep word, every sidecar line naming a
         claim quotes it verbatim, and every claim-bearing sidecar's abstract
         quotes one of its claims and is mirrored verbatim (status=pass)
Exit 1 = at least one violation (status=fail), each on stderr as
         <file>:<line>: <id> (<label>) appears without its label
         <file>:<line>: <id>[, <id>...] cited beside the sweep word "<word>"
         <file>:<line>: <id> cited without its claim quoted verbatim
         <file>:<line>: <id> quote does not match its claim
         <sidecar>:<line>: abstract quotes none of its claims
         <index>:<line>: abstract line differs from <sidecar name>'s abstract
         <index>: no "- <section>: " abstract line for <sidecar name>
Exit 2 = ungradeable, FAIL CLOSED: missing slice or sub-slice dir, no
         RESEARCH.md, no sidecar (at the root without --sub-slice, or in a
         named sub-slice), a sidecar header the parser cannot read, an id:
         that is not a claim ID, a claim with an id: and no claim: text, one
         ID declared twice at the root or in one sub-slice, a root ID a
         sub-slice also declares, two sub-slices sharing a directory name,
         an unreadable or non-UTF-8 file, a parser that cannot be loaded, or a
         usage error (status=ungradeable)

Usage:
  python3 check-restatement-labels.py <slice-dir>
  python3 check-restatement-labels.py <slice-root> --sub-slice <dir> [--sub-slice <dir>]...
  python3 check-restatement-labels.py --help
"""

from __future__ import annotations

import fnmatch
import importlib.util
import re
import sys
from pathlib import Path
from typing import NamedTuple

USAGE = (
    __doc__
    + """
Claim ID grammar: one or more capital letters, an optional hyphen, digits, and
an optional lowercase letter: M1, K9, CI-02, S2a. IDs are unique across the
slice; with --sub-slice, within each sub-slice and against the root. An ID
matches on a line only as a whole token: M1 is not found in M10, and S2 is not
found in S2a.

Output (stdout, one line):
  status=pass ids=<n> labeled=<n> mentions=<n> quoted=<n>
  status=fail violations=<n> ids=<n> labeled=<n> mentions=<n> quoted=<n>
  status=ungradeable
"""
)

LABELS = ("HIGH (single source)", "MEDIUM", "LOW")
CLAIM_ID = re.compile(r"^[A-Z]+-?[0-9]+[a-z]?$")
HEADING = re.compile(r"^ {0,3}(#{1,6})\s+(.*)$")
FENCE = re.compile(r"^ {0,3}(`{3,}|~{3,})")
FETCH_LOG = re.compile(r"\bfetch log\b", re.IGNORECASE)
LABEL_ON_LINE = {
    label: re.compile(r"(?<![A-Za-z])" + re.escape(label) + r"(?![A-Za-z])")
    for label in LABELS
}
SWEEP = re.compile(r"(?<![A-Za-z])(?:every|all|none|only)(?![A-Za-z])", re.IGNORECASE)
QUOTE_LABEL = r"(?: \((?:HIGH \(single source\)|HIGH|MEDIUM|LOW)\))?"


def id_pattern(ids) -> re.Pattern:
    alternatives = "|".join(map(re.escape, sorted(ids, key=len, reverse=True)))
    return re.compile(r"(?<![A-Za-z0-9_])(" + alternatives + r")(?![A-Za-z0-9_])")


def quote_pattern(ids) -> re.Pattern:
    return re.compile(id_pattern(ids).pattern + QUOTE_LABEL + r': "')


def header_value(csa, line: str) -> str:
    found = csa.KEY.match(line)
    if not found or not found.group(2) or found.group(2).strip()[:1] not in ("'", '"'):
        return line
    return f"{found.group(1)}: {csa.scalar(found.group(2))}"


def load_parser():
    """Load check-source-applicability.py, the one sidecar-header parser."""
    path = Path(__file__).resolve().with_name("check-source-applicability.py")
    spec = importlib.util.spec_from_file_location("check_source_applicability", path)
    if spec is None or spec.loader is None:
        raise ImportError(f"cannot load {path}")
    module = importlib.util.module_from_spec(spec)
    sys.dont_write_bytecode = True
    spec.loader.exec_module(module)
    return module


def claims_block(csa, lines: list[str]) -> range:
    found = csa.top_level(lines, "claims", "front matter")
    if found is None:
        return range(0)
    start = found[0]
    end = start + 1
    while end < len(lines):
        body = lines[end].strip()
        if (
            body
            and not body.startswith("#")
            and csa.indent(lines[end]) == 0
            and not csa.DASH.match(body)
        ):
            break
        end += 1
    return range(start, end)


def body_start(lines: list[str]) -> int:
    if not lines or lines[0].rstrip() != "---":
        return 0
    for i in range(1, len(lines)):
        if lines[i].rstrip() == "---":
            return i + 1
    return len(lines)


def sidecars_in(directory: Path) -> list[Path]:
    return sorted(
        p
        for p in directory.iterdir()
        if fnmatch.fnmatchcase(p.name, "RESEARCH-*.md") and p.is_file()
    )


class AbstractCheckContext(NamedTuple):
    sidecars: list[Path]
    headers: dict
    declared: dict[str, Path]
    opener: re.Pattern


def abstract_violations(csa, index: Path, ctx: AbstractCheckContext) -> list[str]:
    lines = csa.read_text(index).splitlines()
    start = body_start(lines)
    body = list(enumerate(lines[start:], start=start + 1))
    violations: list[str] = []
    for sidecar in ctx.sidecars:
        own = {cid for cid, where in ctx.declared.items() if where == sidecar}
        if not own:
            continue
        entry = csa.top_level(
            ctx.headers[sidecar], "abstract", f"{sidecar}: front matter"
        )
        value = csa.scalar(entry[1]) if entry else None
        line_no = entry[0] + 2 if entry else 1
        if not value or not any(m.group(1) in own for m in ctx.opener.finditer(value)):
            violations.append(
                f"{sidecar}:{line_no}: abstract quotes none of its claims"
            )
        if not value:
            continue
        key = f"- {sidecar.name.removeprefix('RESEARCH-').removesuffix('.md')}: "
        mirrors = [(n, line) for n, line in body if line.startswith(key)]
        if not mirrors:
            violations.append(f'{index}: no "{key}" abstract line for {sidecar.name}')
        if any(line[len(key) :] == value for _, line in mirrors):
            continue
        violations.extend(
            f"{index}:{n}: abstract line differs from {sidecar.name}'s abstract"
            for n, _ in mirrors
        )
    return violations


class _ClaimsIndex(NamedTuple):
    declared: dict[str, Path]
    texts: dict[str, str]
    labeled: dict[str, str]
    keys_of: dict[str, list[str]]
    skip: dict[Path, range]
    headers: dict[Path, list[str]]


class _LineContext(NamedTuple):
    path: Path
    lineno: int
    is_index: bool
    outside: str
    matched: set[str]
    mismatched: set[str]


def _collect_declaring(
    csa, slice_dir: Path, sub_slices: list[Path]
) -> tuple[Path, list[Path], list[Path], dict[Path, str]]:
    if not slice_dir.is_dir():
        raise csa.Ungradeable(f"slice directory not found: {slice_dir}")
    index = slice_dir / "RESEARCH.md"
    if not index.is_file():
        raise csa.Ungradeable(f"no index: {index}")
    sidecars = sidecars_in(slice_dir)
    if not sidecars and not sub_slices:
        raise csa.Ungradeable(f"no RESEARCH-*.md sidecar in {slice_dir}")
    declaring = list(sidecars)
    namespace = dict.fromkeys(sidecars, "")
    names: set[str] = set()
    for sub in sub_slices:
        if not sub.is_dir():
            raise csa.Ungradeable(f"sub-slice directory not found: {sub}")
        found = sidecars_in(sub)
        if not found:
            raise csa.Ungradeable(f"no RESEARCH-*.md sidecar in sub-slice {sub}")
        name = sub.resolve().name
        if not name or name in names:
            raise csa.Ungradeable(
                f"sub-slice {sub}: directory name {name!r} is empty or already used"
            )
        names.add(name)
        declaring.extend(found)
        namespace.update(dict.fromkeys(found, name))
    return index, sidecars, declaring, namespace


def _register_claim(
    csa,
    sidecar: Path,
    name: str,
    claim_entry: tuple[int, dict[str, str | None]],
    idx: _ClaimsIndex,
) -> None:
    c_no, claim = claim_entry
    if "id" not in claim:
        return
    cid = claim["id"]
    if cid is None or not CLAIM_ID.match(cid):
        raise csa.Ungradeable(f"{sidecar}: claim {c_no}: id is not a claim ID: {cid}")
    key = f"{name}/{cid}" if name else cid
    clash = key if key in idx.declared else None
    if clash is None:
        owners = idx.keys_of.get(cid, [])
        clash = next((k for k in owners if not name or "/" not in k), None)
    if clash is not None:
        raise csa.Ungradeable(
            f"{sidecar}: claim {c_no}: id {cid} is already declared in {idx.declared[clash]}"
        )
    claim_text = claim.get("claim")
    if not claim_text:
        raise csa.Ungradeable(f"{sidecar}: claim {c_no}: id {cid} has no claim: text")
    idx.declared[key] = sidecar
    idx.texts[key] = claim_text
    confidence = claim.get("confidence")
    if confidence in LABELS and confidence is not None:
        idx.labeled[key] = confidence
    idx.keys_of.setdefault(cid, []).append(key)
    if name:
        idx.keys_of[key] = [key]


def _index_claims(
    csa, declaring: list[Path], namespace: dict[Path, str]
) -> _ClaimsIndex:
    idx = _ClaimsIndex({}, {}, {}, {}, {}, {})
    for sidecar in declaring:
        header = csa.front_matter(sidecar, required=True)
        idx.headers[sidecar] = header
        claims = csa.parse_claims(sidecar, header)
        idx.skip[sidecar] = claims_block(csa, header)
        name = namespace[sidecar]
        for c_no, claim in enumerate(claims, start=1):
            _register_claim(csa, sidecar, name, (c_no, claim), idx)
    return idx


def _update_section_state(
    line: str, fence: str | None, fetch_level: int
) -> tuple[str | None, int]:
    fence_mark = FENCE.match(line)
    heading = HEADING.match(line) if fence is None else None
    if fence_mark:
        if fence is None:
            return fence_mark.group(1), fetch_level
        if line.strip().startswith(fence):
            return None, fetch_level
    elif heading:
        level = len(heading.group(1))
        if fetch_level and level <= fetch_level:
            fetch_level = 0
        if not fetch_level and FETCH_LOG.search(heading.group(2)):
            fetch_level = level
    return fence, fetch_level


def _check_line_quotes(
    path: Path,
    lineno: int,
    text: str,
    opener: re.Pattern[str],
    idx: _ClaimsIndex,
) -> tuple[str, set[str], set[str], int, list[str]]:
    outside = text
    matched: set[str] = set()
    mismatched: set[str] = set()
    quoted = 0
    violations: list[str] = []
    for found in opener.finditer(text):
        token = found.group(1)
        wants = (idx.texts[key] + '"' for key in idx.keys_of[token])
        want = next((w for w in wants if text.startswith(w, found.end())), None)
        if want is not None:
            matched.add(token)
            quoted += 1
            end = found.end() + len(want) - 1
            outside = outside[: found.end()] + " " * (end - found.end()) + outside[end:]
        elif token not in mismatched:
            mismatched.add(token)
            violations.append(
                f"{path}:{lineno}: {token} quote does not match its claim"
            )
    return outside, matched, mismatched, quoted, violations


def _check_line_citations(
    ctx: _LineContext, pattern: re.Pattern[str], idx: _ClaimsIndex
) -> tuple[int, list[str]]:
    violations: list[str] = []
    cited = sorted({m.group(1) for m in pattern.finditer(ctx.outside)})
    tokens_blanked = pattern.sub(lambda m: " " * len(m.group(0)), ctx.outside)
    sweep = SWEEP.search(tokens_blanked) if ctx.is_index and cited else None
    if sweep:
        violations.append(
            f"{ctx.path}:{ctx.lineno}: {', '.join(cited)} cited beside the sweep word "
            f'"{sweep.group(0)}"'
        )
    mentions = 0
    checked: set[str] = set()
    for token in cited:
        if (
            not ctx.is_index
            and token not in ctx.matched
            and token not in ctx.mismatched
        ):
            violations.append(
                f"{ctx.path}:{ctx.lineno}: {token} cited without its claim quoted verbatim"
            )
        keys = idx.keys_of[token]
        for key in keys:
            if key in checked or key not in idx.labeled:
                continue
            checked.add(key)
            mentions += 1
            label = idx.labeled[key]
            if not LABEL_ON_LINE[label].search(ctx.outside):
                shown = token if len(keys) == 1 else key
                violations.append(
                    f"{ctx.path}:{ctx.lineno}: {shown} ({label}) appears without its label"
                )
    return mentions, violations


def _scan_file_citations(
    csa,
    path: Path,
    is_index: bool,
    patterns: tuple[re.Pattern[str], re.Pattern[str]],
    idx: _ClaimsIndex,
) -> tuple[int, int, list[str]]:
    pattern, opener = patterns
    lines = csa.read_text(path).splitlines()
    block = idx.skip.get(path, range(0))
    start = body_start(lines)
    fence: str | None = None
    fetch_level = 0
    mentions = quoted = 0
    violations: list[str] = []
    for i, line in enumerate(lines):
        if i - 1 in block:
            continue
        if i >= start:
            fence, fetch_level = _update_section_state(line, fence, fetch_level)
        if fetch_level:
            continue
        text = header_value(csa, line) if i < start else line
        outside, matched, mismatched, line_quoted, quote_viols = _check_line_quotes(
            path, i + 1, text, opener, idx
        )
        quoted += line_quoted
        violations.extend(quote_viols)
        line_mentions, cite_viols = _check_line_citations(
            _LineContext(path, i + 1, is_index, outside, matched, mismatched),
            pattern,
            idx,
        )
        mentions += line_mentions
        violations.extend(cite_viols)
    return mentions, quoted, violations


def grade(
    csa, slice_dir: Path, sub_slices: list[Path] | None = None
) -> tuple[int, str]:
    index, sidecars, declaring, namespace = _collect_declaring(
        csa, slice_dir, sub_slices or []
    )
    idx = _index_claims(csa, declaring, namespace)

    violations: list[str] = []
    mentions = quoted = 0
    if idx.declared:
        pattern = id_pattern(idx.keys_of)
        opener = quote_pattern(idx.keys_of)
        for path in [index, *sidecars]:
            file_mentions, file_quoted, file_viols = _scan_file_citations(
                csa, path, path == index, (pattern, opener), idx
            )
            mentions += file_mentions
            quoted += file_quoted
            violations.extend(file_viols)
        violations.extend(
            abstract_violations(
                csa,
                index,
                AbstractCheckContext(
                    sidecars=sidecars,
                    headers=idx.headers,
                    declared=idx.declared,
                    opener=opener,
                ),
            )
        )

    counts = f"ids={len(idx.declared)} labeled={len(idx.labeled)} mentions={mentions} quoted={quoted}"
    for line in violations:
        print(line, file=sys.stderr)
    if violations:
        return 1, f"status=fail violations={len(violations)} {counts}"
    return 0, f"status=pass {counts}"


def main(argv: list[str]) -> int:
    slice_arg: str | None = None
    sub_args: list[str] = []
    usage_error: str | None = None
    args = iter(argv[1:])
    for arg in args:
        if arg in ("--help", "-h"):
            print(USAGE, end="")
            return 0
        if arg == "--sub-slice":
            value = next(args, None)
            if value is None or value.startswith("-"):
                usage_error = "--sub-slice needs a directory"
                break
            sub_args.append(value)
        elif arg.startswith("-"):
            usage_error = f"unknown argument: {arg}"
        elif slice_arg is not None:
            usage_error = f"expected exactly one slice directory, got a second: {arg}"
        else:
            slice_arg = arg
    if usage_error is None and slice_arg is None:
        usage_error = "a slice directory is required"
    if usage_error is not None:
        print(f"error: {usage_error}", file=sys.stderr)
        print("status=ungradeable")
        return 2
    try:
        csa = load_parser()
    except (ImportError, OSError, SyntaxError) as exc:
        print(f"error: cannot load the header parser: {exc}", file=sys.stderr)
        print("status=ungradeable")
        return 2
    try:
        code, summary = grade(csa, Path(slice_arg), [Path(s) for s in sub_args])
    except csa.Ungradeable as exc:
        print(f"error: {exc}", file=sys.stderr)
        print("status=ungradeable")
        return 2
    print(summary)
    return code


if __name__ == "__main__":
    sys.exit(main(sys.argv))
