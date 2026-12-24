from __future__ import annotations

import json
import os
import shutil
import subprocess
from pathlib import Path
from typing import Any

PS_SCRIPT = Path(__file__).with_name("ps-tokens.ps1")


class PowerShellUnavailableError(Exception):
    pass


def run_ps_tokens(*args: str) -> list[dict[str, Any]]:
    host = shutil.which("pwsh")
    if host is None:
        raise PowerShellUnavailableError("no PowerShell host: pwsh is not on PATH")
    cmd = [host, "-NoProfile", "-NonInteractive"]
    if os.name == "nt":
        # Default policy: https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_execution_policies
        cmd += ["-ExecutionPolicy", "Bypass"]
    proc = subprocess.run(  # noqa: S603  # false-positive: no shell, the program is pwsh and it runs only the script beside this file
        [*cmd, "-File", str(PS_SCRIPT), *args],
        capture_output=True,
        text=True,
        encoding="utf-8",
        check=False,
    )
    if proc.returncode != 0:
        raise PowerShellUnavailableError(
            f"ps-tokens.ps1 exited {proc.returncode}: {proc.stderr.strip()[:300]}"
        )
    try:
        return [json.loads(line) for line in proc.stdout.splitlines() if line.strip()]
    except json.JSONDecodeError as exc:
        raise PowerShellUnavailableError(
            f"ps-tokens.ps1 output is not JSON: {exc}"
        ) from exc
