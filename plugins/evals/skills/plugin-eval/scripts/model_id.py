#!/usr/bin/env python3
"""model_id - the exact model that a name means, and the one that a result or a trace ran on.

    model_id <family name or full model ID>

Prints one full model ID. A full ID is printed as it is. For a family name (opus, sonnet), the
installed `claude` starts a session on that name and runs only its built-in /usage command, which
makes no model call and needs no sign-in. The session's first event names the exact model:
https://code.claude.com/docs/en/headless

Exit codes: 0 printed; 1 the name is no family or full ID, or `claude` named no model; 2 usage.
Python 3.8+, standard library only.
"""

from __future__ import annotations

import json
import re
import shutil
import subprocess
import sys
from collections.abc import Iterable, Mapping
from typing import Any, cast

FULL_ID = re.compile(r"claude-(?:[a-z]+-)?\d[a-z0-9.-]*")
SUFFIX = re.compile(r"(?:-20\d{6})?(?:\[1m\])?$")
FAMILY = re.compile(r"[a-z]+")
SESSION = [
    *("-p", "/usage", "--safe-mode", "--no-session-persistence"),
    *("--output-format", "stream-json", "--verbose", "--model"),
]
SYNTHETIC = "<synthetic>"
ROLES = (("model", "modelOverride"), ("judge", "judgeModel"))


def _object(value: object) -> Mapping[str, Any]:
    return cast("Mapping[str, Any]", value) if isinstance(value, Mapping) else {}


def plain(name: object) -> str:
    """The name without its release date or long-context mark, which name the same
    model, or an empty string."""
    return SUFFIX.sub("", name) if isinstance(name, str) else ""


def is_full(name: str) -> bool:
    return FULL_ID.fullmatch(plain(name)) is not None


def lead_models(trace: Iterable[object]) -> list[str]:
    """Every model the lead session started on or answered with, in order. A
    subagent may use another model on purpose, so its messages are left out."""
    found: list[str] = []
    for line in map(_object, trace):
        if (line.get("type"), line.get("subtype")) == ("system", "init"):
            model = plain(line.get("model"))
        elif line.get("type") == "assistant" and not line.get("parent_tool_use_id"):
            model = plain(_object(line.get("message")).get("model"))
        else:
            continue
        if model and model != SYNTHETIC and model not in found:
            found.append(model)
    return found


def _ran_on(result: object, key: str) -> str | None:
    """The one model that the recorded name means, or None when the result cannot tell.
    A family name means one model only within one Claude Code version."""
    name = plain(_object(_object(result).get("suite")).get(key))
    if not name or is_full(name):
        return name or None
    version = _object(result).get("claudeVersion")
    return f"{name} on Claude Code {version}" if version else None


def other_models(first: object, second: object) -> str | None:
    """Why the scores of two `claude plugin eval` results do not compare, or None."""
    for role, key in ROLES:
        ran = _ran_on(first, key), _ran_on(second, key)
        if None in ran:
            return (
                f"a result does not say which {role} it ran on; pin it with a full ID"
            )
        if ran[0] != ran[1]:
            return f"the results ran on different {role}s ({ran[0]}; {ran[1]})"
    return None


def version_note(*results: object) -> list[str]:
    """One line when the results ran on more than one Claude Code version."""
    ran = {str(_object(r).get("claudeVersion") or "not recorded") for r in results}
    if len(ran) < 2:
        return []
    return [
        f"note: the Claude Code version differs ({'; '.join(sorted(ran))}), which can"
        " change a score too"
    ]


def _session_model(name: str, claude: str) -> str:
    """The model the installed Claude Code starts a session on when asked for this name."""
    if shutil.which(claude) is None:
        raise ValueError(f"{claude} is not installed, so {name!r} cannot be looked up")
    done = subprocess.run(  # noqa: S603 -- a fixed command; the name is lowercase letters
        [claude, *SESSION, name],
        stdin=subprocess.DEVNULL,
        capture_output=True,
        text=True,
        timeout=60,
        check=False,
    )
    events = [
        json.loads(line) for line in done.stdout.splitlines() if line.startswith("{")
    ]
    models = lead_models(events)
    if not models:
        raise ValueError(f"{claude} named no model for {name!r}: {done.stderr.strip()}")
    return models[0]


def resolve(name: str, claude: str = "claude") -> str:
    """The full ID. `best` and `default` also start a session, but on another family's model."""
    if is_full(name):
        return name
    if FAMILY.fullmatch(name):
        model = _session_model(name, claude)
        if is_full(model) and model.startswith(f"claude-{name}-"):
            return model
    raise ValueError(
        f"{name!r} is not a full model ID or a family name such as opus or sonnet"
    )


def main(argv: list[str]) -> int:
    if len(argv) != 1:
        sys.stderr.write(__doc__ or "")
        return 2
    try:
        print(resolve(argv[0]))
    except (OSError, ValueError, subprocess.TimeoutExpired) as error:
        sys.stderr.write(f"::error::model_id: {error}\n")
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
