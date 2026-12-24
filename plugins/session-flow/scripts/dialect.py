from __future__ import annotations

import json
import re
import shutil
import subprocess
import sys
from pathlib import Path

TYPOS_TIMEOUT_SECONDS = 10
FENCE_RE = re.compile(r"^\s*(```|~~~)")
BLOCKQUOTE_RE = re.compile(r"^\s*>")
DIRECTIVE_RE = re.compile("spellchecker:", re.IGNORECASE)
QUOTED_RE = re.compile(
    r"(?P<ticks>`+)[^\n]*?(?P=ticks)|\"[^\"\n]*\"|“[^”\n]*”|(?<!\w)'[^'\n]*'(?!\w)|\u2018[^\u2019\n]*\u2019|[^\s\"“”`]*[/\\][^\s\"“”`]*|\S+\.\w{1,6}\b"
    r"|\w*_\w*|\w*[a-z][A-Z]\w*|(?<!\S)-\S+"
)


def _blank(match: re.Match[str]) -> str:
    return "\n".join(
        " " * len(part.encode("utf-8")) for part in match.group(0).split("\n")
    )


def _masked_lines(lines: list[str]) -> list[str]:
    masked, fenced = [], False
    for line in lines:
        fence = bool(FENCE_RE.match(line))
        if fenced or fence or BLOCKQUOTE_RE.match(line):
            masked.append(" " * len(line.encode("utf-8")))
        else:
            masked.append(QUOTED_RE.sub(_blank, line))
        if fence:
            fenced = not fenced
    return masked


def _findings(masked: str, cwd: Path | None) -> list[dict]:
    typos = shutil.which("typos")
    if typos is None:
        return []
    try:
        result = subprocess.run(  # noqa: S603  # false-positive: an argument list, no shell
            [typos, "--locale", "en-us", "--format", "json", "-"],
            input=masked.encode("utf-8"),
            capture_output=True,
            cwd=cwd if cwd is not None and cwd.is_dir() else None,
            timeout=TYPOS_TIMEOUT_SECONDS,
            check=False,
        )
    except (OSError, subprocess.TimeoutExpired) as exc:
        sys.stderr.write(
            f"dialect: typos did not run, text left as written: {type(exc).__name__}: {exc}\n"
        )
        return []
    if result.returncode not in (0, 2):
        sys.stderr.write(
            f"dialect: typos exited {result.returncode}, text left as written: "
            f"{result.stderr.decode('utf-8', 'replace').strip()[:300]}\n"
        )
        return []
    found = []
    for raw in result.stdout.decode("utf-8", "replace").splitlines():
        try:
            item = json.loads(raw)
        except ValueError:
            continue
        if item.get("type") == "typo" and len(item.get("corrections") or []) == 1:
            found.append(item)
    return found


def americanize(
    text: str, cwd: Path | None = None, keep: re.Pattern[str] | None = None
) -> tuple[str, list[tuple[str, str]]]:
    return americanize_all([text], cwd, keep)[0]


def americanize_all(
    texts: list[str], cwd: Path | None = None, keep: re.Pattern[str] | None = None
) -> list[tuple[str, list[tuple[str, str]]]]:
    results: list[tuple[str, list[tuple[str, str]]]] = [(text, []) for text in texts]
    live = [i for i, text in enumerate(texts) if text.strip()]
    alone = [i for i in live if DIRECTIVE_RE.search(texts[i])]
    shared = [i for i in live if i not in alone]
    for group in [[i] for i in alone] + ([shared] if shared else []):
        _check_together(texts, group, results, cwd, keep)
    return results


def _check_together(
    texts: list[str],
    group: list[int],
    results: list[tuple[str, list[tuple[str, str]]]],
    cwd: Path | None,
    keep: re.Pattern[str] | None,
) -> None:
    spans: list[tuple[int, int, int]] = []
    masked: list[str] = []
    for i in group:
        unkept = (keep.sub(_blank, texts[i]) if keep else texts[i]).split("\n")
        spans.append((i, len(masked) + 1, len(unkept)))
        masked += _masked_lines(unkept)
    findings = _findings("\n".join(masked), cwd)
    for i, first, count in spans:
        mine = [f for f in findings if first <= f["line_num"] < first + count]
        if mine:
            results[i] = _apply(texts[i], mine, first - 1)


def _apply(
    text: str, findings: list[dict], skip: int
) -> tuple[str, list[tuple[str, str]]]:
    encoded = [line.encode("utf-8") for line in text.split("\n")]
    applied: list[tuple[str, str]] = []
    for item in sorted(
        findings, key=lambda x: (x["line_num"], x["byte_offset"]), reverse=True
    ):
        index, offset = item["line_num"] - 1 - skip, item["byte_offset"]
        typo, fix = item["typo"], item["corrections"][0]
        word = typo.encode("utf-8")
        if (
            not 0 <= index < len(encoded)
            or encoded[index][offset : offset + len(word)] != word
        ):
            continue
        encoded[index] = (
            encoded[index][:offset]
            + fix.encode("utf-8")
            + encoded[index][offset + len(word) :]
        )
        applied.append((typo, fix))
    applied.reverse()
    return "\n".join(line.decode("utf-8") for line in encoded), applied
