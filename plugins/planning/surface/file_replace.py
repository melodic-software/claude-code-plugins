"""One-step replacement of a text file, for every file the interview surface rewrites whole."""

from __future__ import annotations

import os
import secrets
from pathlib import Path
from typing import Any


def replace_file(path: Path, text: str, mode: int = 0o666) -> None:
    """Write text to a temp file of its own beside path, then move it over path.

    The move is session_bridge.replace_into, which retries while a reader holds path (Windows) and
    raises RuntimeError when it gives up. Any failure leaves path as it was and no temp file. text
    is written as UTF-8 with its line endings unchanged; mode is the new file's, less the umask.
    session_bridge loads on the first write, so importing this module brings in no server code.
    """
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
