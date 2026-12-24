from __future__ import annotations

import os
import secrets
from pathlib import Path
from typing import Any


def replace_file(path: Path, text: str, mode: int = 0o666) -> None:
    import session_bridge

    bridge: Any = session_bridge
    tmp = path.with_name(f".{path.name}.{secrets.token_hex(8)}.tmp")
    fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_EXCL, mode)
    try:
        with os.fdopen(fd, "w", encoding="utf-8", newline="") as f:
            f.write(text)
        bridge.replace_into(tmp, path)
    except BaseException:
        tmp.unlink(missing_ok=True)
        raise
