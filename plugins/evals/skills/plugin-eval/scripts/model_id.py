"""Which exact model a result or a trace ran on, and whether two results ran on the same one.

Python 3.8+, standard library only.
"""

from __future__ import annotations

import re
from collections.abc import Iterable, Mapping
from typing import Any, cast

FULL_ID = re.compile(r"claude-(?:[a-z]+-)?\d[a-z0-9.-]*")
PARTS = re.compile(r"(.*?)(?:-(20\d{6}))?(?:\[1m\])?", re.DOTALL)
READ_BY = " read by "
SYNTHETIC = "<synthetic>"
ROLES = (("model", "modelOverride"), ("judge", "judgeModel"))


def _object(value: object) -> Mapping[str, Any]:
    return cast("Mapping[str, Any]", value) if isinstance(value, Mapping) else {}


def _parts(name: object) -> tuple[str, str]:
    """The name without its release date and long-context mark, and that date."""
    found = PARTS.fullmatch(name) if isinstance(name, str) else None
    return (found[1], found[2] or "") if found else ("", "")


def plain(name: object) -> str:
    """The name without its long-context mark, or an empty string."""
    return "-".join(filter(None, _parts(name)))


def is_full(name: object) -> bool:
    return FULL_ID.fullmatch(_parts(name)[0]) is not None


def same_model(first: object, second: object) -> bool:
    """Whether both names mean one model. A name without a release date matches every
    date; two dates are two models. `compare-verdict.mjs` holds the same rule, and
    fixtures/model-pairs.json tests both."""
    (name, date), (other, other_date) = _parts(first), _parts(second)
    return (
        bool(name)
        and name == other
        and (date == other_date or not (date and other_date))
    )


def distinct(names: Iterable[object]) -> list[str]:
    """The different models among these names, in order, each with its date if one has it."""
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
    """Every model the lead session started on or answered with, in order. A
    subagent may use another model on purpose, so its messages are left out."""
    found: list[object] = []
    for line in map(_object, trace):
        if (line.get("type"), line.get("subtype")) == ("system", "init"):
            found.append(line.get("model"))
        elif line.get("type") == "assistant" and not line.get("parent_tool_use_id"):
            found.append(_object(line.get("message")).get("model"))
    return distinct(name for name in found if name != SYNTHETIC)


def _ran_on(result: object, key: str) -> str | None:
    """The one model that the recorded name means, or None when the result cannot tell.
    A family name means one model only within one Claude Code version. A resume-eval
    result names the writer and, after READ_BY, a reader on another model."""
    name = plain(_object(_object(result).get("suite")).get(key))
    if not name or is_full(name.split(READ_BY)[0]):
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
        if not same_model(*ran):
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
