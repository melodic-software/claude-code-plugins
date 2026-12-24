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

from gates import failures, headings  # noqa: E402  # outside-limit: sys.dont_write_bytecode works only when it is set before the import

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
    return headings.outside_fences(lines, FENCE, blank=" \t", unclosed=unclosed)


def iter_h2_sections(text: str) -> Iterator[tuple[str, str, int]]:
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
    return headings.closes_fence(FENCE.match(line), "`" * min_ticks, blank=" \t")


def extract_fences(text: str, *, start_line: int = 1) -> list[Fence]:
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
    shown = payload.replace("\n", "\\n")
    if len(shown) > 80:
        shown = shown[:80] + "…"
    return shown


def is_none_section(body: str) -> bool:
    return body.strip().lower() in NONE_MARKERS


def payload_in_source(payload: str, source: str) -> bool:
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
