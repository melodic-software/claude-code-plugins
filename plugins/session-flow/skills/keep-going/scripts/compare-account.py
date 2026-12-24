#!/usr/bin/env python3
"""Compare the Claude account at a handoff with the account active now.

Exit: 0 compared (state may be unknown); 2 usage error.
"""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[3] / "scripts"))

import claude_cli


def _read(path: str) -> tuple[str | None, str]:
    try:
        return Path(path).read_text(encoding="utf-8"), ""
    except (OSError, UnicodeDecodeError) as exc:
        return None, f"{Path(path).name} unreadable: {type(exc).__name__}"


def _side(org_id: str | None, source: str, reason: str) -> dict[str, str | None]:
    return {"org_id": org_id, "source": source, "reason": reason or None}


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--handoff", help="handoff file written by save_point.py new")
    parser.add_argument(
        "--auth-status", help="saved `claude auth status --json` output"
    )
    args = parser.parse_args(argv)

    if args.handoff is None:
        stop_id, stop_reason, stop_source = None, "no handoff given", "none"
    else:
        text, stop_reason = _read(args.handoff)
        stop_id = None
        if text is not None:
            stop_id, stop_reason = claude_cli.org_id_from_handoff(text)
        stop_source = f"handoff {Path(args.handoff).name}"

    if args.auth_status is None:
        status, reason = claude_cli.auth_status_text()
        active_source = "claude auth status --json"
    else:
        status, reason = _read(args.auth_status)
        active_source = f"auth status file {Path(args.auth_status).name}"
    active_id, active_reason = claude_cli.org_id_from_status(status, reason)

    if stop_id is None or active_id is None:
        state = "unknown"
    else:
        state = "unchanged" if stop_id == active_id else "changed"
    print(
        json.dumps(
            {
                "stop": _side(stop_id, stop_source, stop_reason),
                "active": _side(active_id, active_source, active_reason),
                "state": state,
            },
            indent=2,
        )
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
