"""Saved round-file markdown formatting and bare-id naming for the planning surface."""

from __future__ import annotations

import re
import shutil
import subprocess
import sys
from pathlib import Path
from typing import Any, cast

HERE = Path(__file__).resolve().parent
sys.dont_write_bytecode = True
if str(HERE) not in sys.path:
    sys.path.insert(0, str(HERE))

import exporters as _exporters  # noqa: E402
from round_register import round_entries, scope_line  # noqa: E402
from round_render import (  # noqa: E402
    LIST_ITEM,
    QUESTION_LINE,
    FenceState,
    fence_step,
    question_id,
)
from round_store import read_input, replace_text  # noqa: E402

exporters: Any = _exporters

ROUND_CHECK = HERE.parent / "scripts" / "check-round-codes.sh"
ROUND_FIX = re.compile(r"^(bare|emphasis|missing)=([0-9]+)(?::(\S+))?$")
SCOPE_LINE = re.compile(r"^[^ -~]*[ \t]*(?:\*\*|__)?Scope check(?:\*\*|__)?:")
EMPHASIS_SKIP = re.compile(r"(`[^`]*`|[^ \t()`]*[/.][^ \t()`]*:[0-9][0-9,-]*)")
BOLD = re.compile(r"\*\*(.+?)\*\*|(?<![A-Za-z0-9_])__(?=[^ _])(.+?)__")
ITALIC = re.compile(
    r"(?<![*A-Za-z0-9])\*([^ *](?:[^*]*[^ *])?)\*(?![*A-Za-z0-9])"
    r"|(?<![A-Za-z0-9_])_([^ _](?:[^_]*[^ _])?)_(?![A-Za-z0-9_])"
    r"|~~(.*?)~~"
)
NAMED_AFTER = re.compile(
    r"[ \t]*(?::|\(|,|[ \t]-|\u2013|—)[ \t`*_\"]*([A-Za-z][A-Za-z0-9_]*)"
)
CONNECTIVES = {
    "and",
    "or",
    "but",
    "so",
    "then",
    "which",
    "that",
    "since",
    "because",
    "while",
    "as",
}
KEEP_BOLD_LABEL = re.compile(
    r"^[^ -~]*[ \t]*(?:\*\*|__)?(?:My recommendation|Withheld|Discovery"
    r"|Strong answer|No recommendation)(?:\*\*|__)?:"
)


def plain_emphasis(line: str, keep_bold: bool) -> str:
    """`line` with the emphasis check-round-codes.sh fails removed outside inline code and
    `path:line` citations, which the check skips too."""
    parts = EMPHASIS_SKIP.split(line)
    for i in range(0, len(parts), 2):
        s = parts[i]
        if not keep_bold:
            s = BOLD.sub(lambda m: m.group(1) or m.group(2), s)
        s = ITALIC.sub(lambda m: next(g for g in m.groups() if g is not None), s)
        parts[i] = s.replace("~~", "")
    return "".join(parts)


def round_codes(ledger: str, round_text: str) -> tuple[set[str], set[str]]:
    """(exact, folded): the codes check-round-codes.sh reads. Exact: the ledger's `- Q|C|F|S|P<N> |`
    row ids and the round's own question ids; folded: the ledger's `**Session shorthand:**` terms,
    lowercased. Fenced lines are skipped."""
    exact: set[str] = set()
    folded: set[str] = set()
    fence: FenceState = None
    gloss = False
    for raw in ledger.splitlines():
        fence, fenced = fence_step(fence, raw)
        if fenced:
            continue
        if m := re.match(r"[ \t]*- ([QCFSP][0-9]+)[ \t]*\|", raw):
            exact.add(m.group(1))
            gloss = False
        elif re.fullmatch(r"\*\*Session shorthand:\*\*[ \t]*", raw):
            gloss = True
        elif gloss and raw.strip():
            if t := re.match(r"[ \t]*- ([^:]+):", raw):
                folded.add(re.sub(r"[`*_]", "", t.group(1)).strip().lower())
            else:
                gloss = False
    fence = None
    for raw in round_text.splitlines():
        fence, fenced = fence_step(fence, raw)
        if not fenced and (q := question_id(raw)):
            exact.add(q)
    return exact, folded


def is_named(line: str, start: int, end: int, codes: tuple[set[str], set[str]]) -> bool:
    """Whether the id at line[start:end] is named, by check-round-codes.sh's `named()` rule;
    codes is round_codes()'s pair."""
    exact, folded = codes
    after = line[end:].lstrip('`*_"')
    m = NAMED_AFTER.match(after)
    word = m.group(1) if m else ""
    connective = after.lstrip(" \t").startswith(",") and word.lower() in CONNECTIVES
    if m and not connective and word not in exact and word.lower() not in folded:
        return True
    before = line[:start].rstrip('`*_"')
    return bool(
        re.search(r"[A-Za-z][^()]*\([ \t]*$", before)
        and re.match(r"[ \t]*[),;]", after)
    )


def name_first_bare(
    line: str, qid: str, topic: str, codes: tuple[set[str], set[str]]
) -> str:
    """line with its first bare use of qid named as `qid (topic)`."""
    for m in re.finditer(rf"\b{qid}\b", line):
        if not is_named(line, m.start(), m.end(), codes):
            new = f"{line[: m.start()]}{qid} ({topic}){line[m.end() :]}"
            return new if is_named(new, m.start(), m.end(), codes) else line
    return line


def _run_round_check(path: Path, a: Any) -> str:
    args = [
        "--ledger",
        str(a.ledger),
        *(["--pacing", a.pacing] if a.pacing else []),
        str(path),
    ]
    bash = shutil.which("bash") or "bash"
    try:
        r = subprocess.run(  # noqa: S603
            [bash, str(ROUND_CHECK), *args],
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="replace",
            check=False,
        )
    except OSError as e:
        sys.exit(f"check-round-codes.sh did not run: {e}")
    if r.returncode == 2:
        sys.exit(r.stderr.strip() or "check-round-codes.sh exit 2")
    return r.stdout


def _collect_topics(text: str, ledger: str, round_file: str | Path) -> dict[str, str]:
    topics = {
        q: tail[len("topic:: ") :]
        for q, _, _, tail, *_ in round_entries(text, round_file)
        if tail.startswith("topic:: ")
    }
    for n, _, _, _, res, _ in exporters.parse_register(ledger):
        tail: str = cast(str, exporters.split_tags(res)[1])
        m = re.search(r"(?:^|; )topic:: ([^;]+)", tail)
        if m:
            topics.setdefault(f"Q{n}", m.group(1).strip())
    return topics


def _apply_scope_fix(
    lines: list[str], scope: str, text: str, ledger: str, a: Any
) -> list[str]:
    fixed: list[str] = []
    first = next(
        (
            i
            for i, line in enumerate(lines)
            if QUESTION_LINE.match(line) and not LIST_ITEM.match(line)
        ),
        len(lines),
    )
    at = [i for i in range(first) if SCOPE_LINE.match(lines[i])]
    if scope == "single-scope-check" and len(at) > 1:
        for i in reversed(at[1:]):
            del lines[i]
            fixed.append(f"fixed={i + 1}:scope-check:duplicate")
    elif scope == "scope-check" and not at:
        existing = {f"Q{n}" for n, *_ in exporters.parse_register(ledger)}
        new = sum(1 for e in round_entries(text, a.round_file) if e[0] not in existing)
        heads = [i for i in range(first) if lines[i].strip()]
        restated = len(heads) > 1 and bool(
            re.match(r"[^A-Za-z0-9]*Problem, as I read it", lines[heads[1]])
        )
        keep = 2 if a.pacing == "single" or restated else 1
        pos = heads[min(keep, len(heads)) - 1] + 1 if heads else 0
        lines.insert(pos, scope_line(ledger, new))
        fixed.append(f"fixed={pos + 1}:scope-check")
    return fixed


def _apply_check_fixes(
    check_stdout: str,
    lines: list[str],
    topics: dict[str, str],
    codes: tuple[set[str], set[str]],
) -> tuple[list[str], str | None]:
    fixed: list[str] = []
    scope: str | None = None
    for out in check_stdout.splitlines():
        m = ROUND_FIX.match(out.strip())
        if not m:
            continue
        kind, no, what = m.group(1), int(m.group(2)), m.group(3)
        if (
            kind == "bare"
            and what
            and exporters.QN.match(what)
            and what in topics
            and no <= len(lines)
        ):
            new = name_first_bare(lines[no - 1], what, topics[what], codes)
            if new != lines[no - 1]:
                lines[no - 1] = new
                fixed.append(f"fixed={no}:bare:{what}")
        elif kind == "emphasis" and no <= len(lines):
            line = lines[no - 1]
            keep = bool(
                (QUESTION_LINE.match(line) and not LIST_ITEM.match(line))
                or KEEP_BOLD_LABEL.match(line)
            )
            new = plain_emphasis(line, keep)
            if new != line:
                lines[no - 1] = new
                fixed.append(f"fixed={no}:emphasis")
        elif kind == "missing" and what in ("scope-check", "single-scope-check"):
            scope = what
    return fixed, scope


def cmd_fmt(_d: Path | None, a: Any) -> None:
    if a.round < 1:
        sys.exit(f"refused: --round must be 1 or more, not {a.round}")
    path = Path(a.round_file)
    text: str = cast(str, read_input(path, "round file", newline=""))
    ledger: str = cast(str, read_input(a.ledger, "ledger"))
    check_stdout = _run_round_check(path, a)
    codes = round_codes(ledger, text)
    eol = "\r\n" if "\r\n" in text else "\n"
    lines = text.splitlines()
    topics = _collect_topics(text, ledger, a.round_file)
    fixed, scope = _apply_check_fixes(check_stdout, lines, topics, codes)
    if scope:
        fixed.extend(_apply_scope_fix(lines, scope, text, ledger, a))
    if fixed:
        replace_text(
            path, eol.join(lines) + (eol if text.endswith(("\n", "\r")) else ""), "fmt"
        )
    print("\n".join([*fixed, f"fixed={len(fixed)}"]))
