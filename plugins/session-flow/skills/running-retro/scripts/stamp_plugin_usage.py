#!/usr/bin/env python3
# test-scope: plugins/session-flow/.claude-plugin/plugin.json
"""Stamp a session's plugin usage into its running-retro ledger frontmatter.

The `plugin_usage` key is a public artifact: other plugins read it from the
ledger instead of running session-flow's parser. Its value is one line of JSON,
the parser's `data.plugin_usage` for the whole session, so each stamp replaces
the last.

Exit 0 when stamped, 1 when the ledger is left as it was.
"""

from __future__ import annotations

import argparse
import json
import os
import re
import subprocess
import sys
from pathlib import Path
from typing import cast

_PLUGIN_SCRIPTS = Path(__file__).resolve().parents[3] / "scripts"
if str(_PLUGIN_SCRIPTS) not in sys.path:
    sys.path.insert(0, str(_PLUGIN_SCRIPTS))

import plugin_paths  # noqa: E402  (plugin-level scripts/plugin_paths.py)

_PARSER = _PLUGIN_SCRIPTS / "parse_transcript.py"
_FRONTMATTER = re.compile(r"\A---\n(.*?)\n---\n", re.DOTALL)
_PARSE_TIMEOUT_SECONDS = 300


def read_usage(session_id: str, session_data_dir: str) -> dict[str, object] | None:
    """The parser's `plugin_usage` for one session, or None when it has none."""
    try:
        run = subprocess.run(  # noqa: S603 -- runs local parse_transcript.py with sys.executable
            [sys.executable, str(_PARSER), session_id, session_data_dir],
            capture_output=True,
            encoding="utf-8",
            errors="replace",
            timeout=_PARSE_TIMEOUT_SECONDS,
            check=False,
        )
        usage = json.loads(run.stdout)["data"]["plugin_usage"]
    except (OSError, subprocess.SubprocessError, ValueError, LookupError, TypeError):
        return None
    return cast("dict[str, object]", usage) if isinstance(usage, dict) else None


def stamp(ledger: Path, usage: dict[str, object]) -> bool:
    """Replace the ledger's `plugin_usage` frontmatter line with `usage`."""
    try:
        text = ledger.read_text(encoding="utf-8")
    except OSError:
        return False
    match = _FRONTMATTER.match(text)
    if match is None:
        return False
    lines = [
        line for line in match[1].split("\n") if not line.startswith("plugin_usage:")
    ]
    lines.append(f"plugin_usage: {json.dumps(usage, ensure_ascii=False)}")
    stamped = "---\n" + "\n".join(lines) + "\n---\n" + text[match.end() :]
    payload = stamped.replace("\n", os.linesep)
    return plugin_paths.write_error(ledger, payload, keep_mode=True) is None


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--ledger", required=True, type=Path)
    parser.add_argument("--session-id", required=True)
    parser.add_argument("--session-data-dir", required=True)
    args = parser.parse_args()
    usage = read_usage(args.session_id, args.session_data_dir)
    if usage is None:
        print("plugin_usage not stamped: the parser returned none", file=sys.stderr)
        return 1
    if not stamp(args.ledger, usage):
        print("plugin_usage not stamped: no ledger frontmatter", file=sys.stderr)
        return 1
    skills = cast("dict[str, object]", usage.get("skills", {}))
    print(f"plugin_usage stamped: {len(skills)} skill(s)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
