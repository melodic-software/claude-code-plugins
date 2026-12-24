from __future__ import annotations

import os
import shutil
import sys

# https://docs.python.org/3/library/shutil.html#shutil.which
MIN_PYTHON = (3, 12) if sys.platform == "win32" else (3, 10)


def require_python(script: str) -> None:
    if sys.version_info < MIN_PYTHON:
        print(
            f"{script} needs Python {MIN_PYTHON[0]}.{MIN_PYTHON[1]} or later, "
            f"not {sys.version_info[0]}.{sys.version_info[1]}: install it from "
            "https://www.python.org/downloads/ and run the script with it",
            file=sys.stderr,
        )
        sys.exit(2)


def skip_working_directory_in_lookups() -> None:
    os.environ["NODEFAULTCURRENTDIRECTORYINEXEPATH"] = "1"


def find_git() -> str | None:
    skip_working_directory_in_lookups()
    return shutil.which("git")
