"""Check plugin eval trees for raw Claude Code session JSONL transcripts.

Exit codes:
  0  Clean
  1  Raw transcript markers found (stderr)
  2  Environment or usage error (stderr)
"""

from __future__ import annotations

import sys
from pathlib import Path
from typing import NoReturn


def die(message: str) -> NoReturn:
    print(f"check-eval-raw-transcripts: {message}", file=sys.stderr)
    raise SystemExit(2)


def collect_eval_roots(plugins_dir: Path) -> list[Path]:
    eval_roots: list[Path] = []
    for plugin_dir in sorted(plugins_dir.iterdir()):
        if not plugin_dir.is_dir():
            continue
        top_eval = plugin_dir / "evals"
        if top_eval.is_dir():
            eval_roots.append(top_eval)
        skills_dir = plugin_dir / "skills"
        if skills_dir.is_dir():
            eval_roots.extend(
                p for p in sorted(skills_dir.glob("*/evals")) if p.is_dir()
            )
    return eval_roots


def has_raw_transcript_markers(text: str) -> bool:
    if '"sessionId"' in text and ('"parentUuid"' in text or '"isSidechain"' in text):
        return True
    return '"parentUuid"' in text and '"requestId"' in text


def main() -> None:
    if len(sys.argv) != 2:
        die("usage: check-eval-raw-transcripts.py <repository root>")
    root = Path(sys.argv[1])
    plugins_dir = root / "plugins"
    if not plugins_dir.is_dir():
        die(f"no plugins directory under {root}")

    checked = 0
    findings: list[str] = []
    for eval_root in collect_eval_roots(plugins_dir):
        for path in sorted(eval_root.rglob("*")):
            if not path.is_file():
                continue
            checked += 1
            try:
                text = path.read_text(encoding="utf-8", errors="ignore")
            except OSError as err:
                die(f"cannot read {path}: {err}")
            if has_raw_transcript_markers(text):
                rel = path.relative_to(root).as_posix()
                findings.append(
                    f"{rel}: raw Claude Code session JSONL transcript markers found"
                )

    if findings:
        for line in findings:
            print(line, file=sys.stderr)
        print(
            f"check-eval-raw-transcripts: {len(findings)} finding(s).",
            file=sys.stderr,
        )
        raise SystemExit(1)

    print(f"check-eval-raw-transcripts: {checked} eval file(s) clean.")


if __name__ == "__main__":
    main()
