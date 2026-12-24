"""Shared parsing and CLI scaffolding for the docpage-digest standing gates.

Stdlib only. Python 3.10+. Both gates stay standalone-runnable: they insert
this directory on sys.path and import from here. Parsing is exact — no
``.strip()`` on fence payloads — because a per-line strip is how indented-fence
corruption and a load-bearing trailing space earned a clean quote-gate result.
"""

from __future__ import annotations

import argparse
import contextlib
import pathlib
import re
import sys
from collections.abc import Callable, Iterator
from typing import NamedTuple, NoReturn

sys.dont_write_bytecode = True
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parents[3] / "lib"))

from gates import failures, headings  # noqa: E402  # outside-limit: Python reads dont_write_bytecode at import, so it is set above

MIN_PYTHON = (3, 10)

CLAIM_LABEL = re.compile(r"^\*\*C(\d+)\.\*\*")
ATX_H2 = headings.atx_heading(
    level=2, max_indent=0, title_required=True, trail=headings.TRAIL_WHITESPACE
)
FENCE: re.Pattern[str] = headings.fence(chars="`", indent=headings.INDENT_SPACES_TABS)
NONE_MARKERS = frozenset(
    {"none", "n/a", "(none)", "no prompt snippets", "no snippets", "none."}
)
ECHO_LIMIT = 50


class Failures(failures.Failures):
    """Named check failures; only the first ``ECHO_LIMIT`` are echoed."""

    def __init__(self, prog: str):
        super().__init__(prog, echo_limit=ECHO_LIMIT)


class Fence(NamedTuple):
    start_line: int
    indented: bool
    payload: str


class Claim(NamedTuple):
    number: int
    label_line: int
    fence: Fence | None
    unfenced_blockquote: bool
    unfenced_inline_code: bool


def use_utf8_streams() -> None:
    """Re-encode stdout and stderr as UTF-8 before a gate writes anything.

    Both gates echo source bytes back through ``preview_payload`` and both
    print a non-ASCII character in their own summary line, so a console whose
    default encoding is not UTF-8 (cp1252 on a stock Windows terminal) raises
    ``UnicodeEncodeError`` and the run reports itself as a gate bug even when
    the digest is clean. ``backslashreplace`` keeps one unrenderable byte from
    aborting a run. A stream with no ``reconfigure`` is left alone.
    """
    for stream in (sys.stdout, sys.stderr):
        reconfigure = getattr(stream, "reconfigure", None)
        if reconfigure is None:
            continue
        with contextlib.suppress(OSError, ValueError):
            reconfigure(encoding="utf-8", errors="backslashreplace")


def fail(prog: str, code: int, message: str) -> NoReturn:
    sys.stderr.write(f"{prog}: ERROR: {message}\n")
    raise SystemExit(code)


def parse_gate_args(
    prog: str, description: str, argv: list[str] | None, *, with_source: bool = True
) -> argparse.Namespace:
    """Repeatable ``--digest`` paths, plus one ``--source`` unless turned off."""
    parser = argparse.ArgumentParser(
        prog=prog,
        description=description,
        epilog=(
            "exit codes: 0 all checks passed; 1 one or more named check "
            "failures; 2 unusable input; 3 internal gate bug"
        ),
    )
    if with_source:
        parser.add_argument(
            "--source", required=True, help="Immutable source.md / source.txt"
        )
    parser.add_argument(
        "--digest",
        action="append",
        default=[],
        dest="digests",
        help="Digest file (repeatable; at least one required)",
    )
    args = parser.parse_args(argv)
    if not args.digests:
        fail(prog, 2, "no --digest given; nothing to parse is not a PASS.")
    return args


def run_gate(prog: str, main: Callable[[], int]) -> NoReturn:
    """Version floor, UTF-8 streams, then ``main`` under the exit-3 bug net."""
    if sys.version_info < MIN_PYTHON:
        sys.stderr.write(
            f"{prog}: ERROR: Python {MIN_PYTHON[0]}.{MIN_PYTHON[1]}+ required.\n"
        )
        sys.exit(2)
    use_utf8_streams()
    try:
        sys.exit(main())
    except Exception as exc:
        sys.stderr.write(
            f"{prog}: ERROR: internal failure {type(exc).__name__}: {exc}. "
            f"This is a gate bug; the run is NOT clean.\n"
        )
        sys.exit(3)


def read_text(path: str, prog: str, what: str) -> str:
    try:
        with pathlib.Path(path).open("rb") as fh:
            raw = fh.read()
    except OSError as exc:
        fail(prog, 2, f"cannot read {what} {path!r}: {exc}")
    if not raw:
        fail(prog, 2, f"{what} {path!r} is empty (0 bytes).")
    try:
        return raw.decode("utf-8")
    except UnicodeDecodeError as exc:
        fail(prog, 2, f"{what} {path!r} is not UTF-8: {exc}")


def split_lines(text: str) -> list[str]:
    return (text[:-1] if text.endswith("\n") else text).split("\n")


def outside_fences(
    lines: list[str], *, unclosed: str | None = None
) -> Iterator[tuple[int, str]]:
    """``headings.outside_fences`` under the digest fence rules."""
    return headings.outside_fences(lines, FENCE, blank=" \t", unclosed=unclosed)


def iter_h2_sections(text: str) -> Iterator[tuple[str, str, int]]:
    """Yield (heading-rest, section-body, heading-line-number) for each ``## ``.

    H2-looking lines inside a fence are payload, not section boundaries —
    a verbatim quote of a docs heading must not truncate Key claims.
    """
    lines = split_lines(text)
    starts: list[tuple[int, str]] = []
    for idx, line in outside_fences(lines):
        match = ATX_H2.match(line)
        if match:
            starts.append((idx, match.group(2)))
    for i, (idx, title) in enumerate(starts):
        end = starts[i + 1][0] if i + 1 < len(starts) else len(lines)
        body = "\n".join(lines[idx + 1 : end])
        yield title, body, idx + 1


def find_section(text: str, prefix: str) -> tuple[str, str, int] | None:
    """First H2 whose title starts with ``prefix`` (case-insensitive)."""
    wanted = prefix.lower()
    for title, body, line in iter_h2_sections(text):
        if title.lower().startswith(wanted):
            return title, body, line
    return None


def _is_fence_opener(line: str) -> tuple[bool, bool, int]:
    match = FENCE.match(line)
    if not match:
        return False, False, 0
    return True, match.start(1) > 0, len(match.group(1))


def _is_fence_closer(line: str, min_ticks: int) -> bool:
    """CommonMark: a closer is backticks-only, length >= the opener."""
    return headings.closes_fence(FENCE.match(line), "`" * min_ticks, blank=" \t")


def extract_fences(text: str, *, start_line: int = 1) -> list[Fence]:
    """Column-aware fence walk. An indented opener is recorded, not repaired."""
    lines = split_lines(text)
    fences: list[Fence] = []
    i = 0
    while i < len(lines):
        is_open, indented, ticks = _is_fence_opener(lines[i])
        if not is_open:
            i += 1
            continue
        opener_line = start_line + i
        i += 1
        body_lines: list[str] = []
        closed = False
        while i < len(lines):
            if _is_fence_closer(lines[i], ticks):
                closed = True
                break
            body_lines.append(lines[i])
            i += 1
        if not closed:
            raise ValueError(f"unclosed fence opening at line {opener_line}")
        fences.append(Fence(opener_line, indented, "\n".join(body_lines)))
        i += 1
    return fences


def parse_claims(section_body: str, *, start_line: int = 1) -> list[Claim]:
    """Parse ``**CN.**`` labels and the fence that must follow each one."""
    lines = split_lines(section_body)
    labels: list[tuple[int, re.Match[str]]] = []
    for i, line in enumerate(lines):
        match = CLAIM_LABEL.match(line)
        if match:
            labels.append((i, match))
    claims: list[Claim] = []
    for n, (idx, match) in enumerate(labels):
        end = labels[n + 1][0] if n + 1 < len(labels) else len(lines)
        block = "\n".join(lines[idx + 1 : end])
        block_start = start_line + idx + 1
        try:
            fences = extract_fences(block, start_line=block_start)
        except ValueError:
            fences = []
        fence = fences[0] if fences else None
        prose = block.split("```", 1)[0] if fences else block
        has_bq = bool(re.search(r"(?m)^>", prose))
        has_inline = bool(re.search(r"(?<!`)`[^`\n]+`(?!`)", prose))
        claims.append(
            Claim(
                number=int(match.group(1)),
                label_line=start_line + idx,
                fence=fence,
                unfenced_blockquote=has_bq,
                unfenced_inline_code=has_inline,
            )
        )
    return claims


def preview_payload(payload: str) -> str:
    """First 80 chars of a payload with newlines escaped, for failure text."""
    shown = payload.replace("\n", "\\n")
    if len(shown) > 80:
        shown = shown[:80] + "…"
    return shown


def is_none_section(body: str) -> bool:
    """True only for an explicit none-marker. Blank is not an assertion."""
    return body.strip().lower() in NONE_MARKERS


def payload_in_source(payload: str, source: str) -> bool:
    """Exact contiguous match. No strip, no whitespace forgiveness.

    A payload that is a prefix of a source line and leaves only trailing
    spaces/tabs on that line is a *lost trailing space*, not a match —
    ``"keep me" in "keep me \\n"`` is True, and that is the hook defect.
    Mid-line substrings whose remainder is real text still match.
    An empty payload is never a match (``str.find('')`` is always 0).
    """
    if not payload:
        return False
    start = 0
    while True:
        idx = source.find(payload, start)
        if idx < 0:
            return False
        after = idx + len(payload)
        eol = source.find("\n", after)
        rest_of_line = source[after:] if eol < 0 else source[after:eol]
        lost_trailing = (
            bool(rest_of_line)
            and rest_of_line.strip(" \t") == ""
            and not payload.endswith((" ", "\t"))
        )
        if not lost_trailing:
            return True
        start = idx + 1
