#!/usr/bin/env python3
from __future__ import annotations

import json
import sys
from pathlib import Path

if str(_LIB_DIR := Path(__file__).resolve().parents[3] / "lib") not in sys.path:
    sys.path.insert(0, str(_LIB_DIR))

import install_authority

_PLUGIN_ROOT = _LIB_DIR.parent


def context_text(argv: list[str] | None = None) -> str:
    args = sys.argv[1:] if argv is None else argv
    auth = install_authority.resolve_install_authority(
        plugin_root=install_authority.parse_plugin_root_arg(args),
        authorized_data_root=install_authority.parse_authorized_data_root_arg(args),
    )
    python = install_authority.display_python()
    engine = install_authority.display_path(
        install_authority.engine_script_path(_PLUGIN_ROOT)
    )
    data_root = install_authority.display_data_root(auth.data_root)
    root_line = (
        f'data_root: "{data_root}"'
        if data_root
        else f"data_root: none. {install_authority.NO_DATA_ROOT_REASON}"
    )
    return (
        "disk-hygiene guard values:\n"
        f'hook_python: "{python}"\n'
        f'engine: "{engine}"\n'
        f"{root_line}"
    )


def main() -> int:
    try:
        sys.stdin.read()
        text = context_text()
    except Exception:
        return 0
    print(
        json.dumps(
            {
                "hookSpecificOutput": {
                    "hookEventName": "UserPromptExpansion",
                    "additionalContext": text,
                }
            }
        )
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
