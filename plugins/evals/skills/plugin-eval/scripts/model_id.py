#!/usr/bin/env python3
"""model_id - the exact model that a name means, and the one that a result or a trace ran on.

    model_id <family name or full model ID>

Prints one full model ID. A full ID is printed as it is. For a family name (opus, sonnet), the
installed `claude` starts a session on that name and runs only its built-in /usage command, which
makes no model call and needs no sign-in. The session's first event names the exact model:
https://code.claude.com/docs/en/headless

Exit codes: 0 printed; 1 the name is no family or full ID, or `claude` named no model; 2 usage.
Python 3.10+, standard library only.
"""

from __future__ import annotations

import json
import re
import shutil
import subprocess
import sys
from collections.abc import Iterable, Mapping
from typing import Any, cast

FULL_ID = re.compile(r"claude-(?:[a-z]+-)?\d[a-z0-9.-]*(?<!-latest)(?<![.-])")
PARTS = re.compile(r"(.*?)(?:-(20\d{6}))?(?:\[1m\])?", re.DOTALL)
READ_BY = " read by "
FAMILY = re.compile(r"[a-z]+")
SESSION = [
    *("-p", "/usage", "--safe-mode", "--no-session-persistence"),
    *("--output-format", "stream-json", "--verbose", "--model"),
]
SYNTHETIC = "<synthetic>"
ROLES = (("model", "modelOverride"), ("judge", "judgeModel"))


def _object(value: object) -> Mapping[str, Any]:
    return cast("Mapping[str, Any]", value) if isinstance(value, Mapping) else {}


def _parts(name: object) -> tuple[str, str]:
    found = PARTS.fullmatch(name) if isinstance(name, str) else None
    return (found[1], found[2] or "") if found else ("", "")


def plain(name: object) -> str:
    return "-".join(filter(None, _parts(name)))


def is_full(name: object) -> bool:
    return FULL_ID.fullmatch(_parts(name)[0]) is not None


def same_model(first: object, second: object) -> bool:
    (name, date), (other, other_date) = _parts(first), _parts(second)
    return (
        bool(name)
        and name == other
        and (date == other_date or not (date and other_date))
    )


def distinct(names: Iterable[object]) -> list[str]:
    found: list[str] = []
    for name in filter(None, map(plain, names)):
        for at, known in enumerate(found):
            if same_model(known, name):
                found[at] = max(known, name, key=len)
                break
        else:
            found.append(name)
    return found


def lead_models(trace: Iterable[object]) -> list[str]:
    found: list[object] = []
    for line in map(_object, trace):
        if (line.get("type"), line.get("subtype")) == ("system", "init"):
            found.append(line.get("model"))
        elif line.get("type") == "assistant" and not line.get("parent_tool_use_id"):
            found.append(_object(line.get("message")).get("model"))
    return distinct(name for name in found if name != SYNTHETIC)


def _ran_on(result: object, key: str) -> str | None:
    name = plain(_object(_object(result).get("suite")).get(key))
    if not name or is_full(name.split(READ_BY)[0]):
        return name or None
    version = _object(result).get("claudeVersion")
    return f"{name} on Claude Code {version}" if version else None


def other_models(first: object, second: object) -> str | None:
    for role, key in ROLES:
        ran = _ran_on(first, key), _ran_on(second, key)
        if None in ran:
            return (
                f"a result does not say which {role} it ran on; pin it with a full ID"
            )
        if not same_model(*ran):
            return f"the results ran on different {role}s ({ran[0]}; {ran[1]})"
    return None


def version_note(*results: object) -> list[str]:
    ran = {str(_object(r).get("claudeVersion") or "not recorded") for r in results}
    if len(ran) < 2:
        return []
    return [
        f"note: the Claude Code version differs ({'; '.join(sorted(ran))}), which can"
        " change a score too"
    ]


def _session_model(name: str, claude: str) -> str:
    if shutil.which(claude) is None:
        raise ValueError(f"{claude} is not installed, so {name!r} cannot be looked up")
    done = subprocess.run(  # noqa: S603  # false-positive: no shell, and FAMILY admits only lowercase letters in the name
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
