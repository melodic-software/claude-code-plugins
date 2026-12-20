"""Read-only doctor and schema/rebuild validation commands for the planning surface."""

from __future__ import annotations

import json
import re
import sys
from collections.abc import Callable
from pathlib import Path
from typing import Any, cast

HERE = Path(__file__).resolve().parent
sys.dont_write_bytecode = True
if str(HERE) not in sys.path:
    sys.path.insert(0, str(HERE))

import interview_server as _server  # noqa: E402
import schema as _schema  # noqa: E402
from round_inspect import effective  # noqa: E402
from round_store import load, plugin_version, read_input  # noqa: E402

_server_mod: Any = _server
_schema_mod: Any = _schema

EMPTY_RESPONSES: dict[str, Any] = cast(dict[str, Any], _server_mod.EMPTY_RESPONSES)
load_json: Any = _server_mod.load_json
proposal_answer: Any = _server_mod.proposal_answer
rebuild_responses: Any = _server_mod.rebuild_responses

LEDGER_VERSION = re.compile(r"^Planning version: *(\d+\.\d+\.\d+\S*)", re.M)


def _missing_basis(q: dict[str, Any]) -> bool:
    return not str(q.get("basis") or "").strip()


def _missing_checked_against(q: dict[str, Any]) -> bool:
    return "Checked against:" not in str(q.get("facts") or "")


def cmd_doctor(d: Path, a: Any) -> None:
    """Report what the running version needs and the ledger or page lacks; write nothing. Exit 1 on any missing element."""
    running = plugin_version() or "unknown"
    text: str = cast(str, read_input(a.ledger, "ledger"))
    missing = [
        f"{a.ledger} has no `{heading}` section"
        for heading in ("## Constraint ledger", "## Open-question register")
        if not re.search(rf"^{re.escape(heading)}\s*$", text, re.M)
    ]
    has_page = (d / "questions.json").is_file()
    doc: dict[str, Any] = load(d) if has_page else {"questions": [], "meta": {}}
    r: dict[str, Any] = cast(
        dict[str, Any], load_json(d / "responses.json", EMPTY_RESPONSES)
    )
    resp: dict[str, Any] = cast(dict[str, Any], r.get("responses", {}))
    questions: list[dict[str, Any]] = cast(list[dict[str, Any]], doc["questions"])
    live = [
        q
        for q in questions
        if not q.get("archived")
        and not q.get("supersededBy")
        and proposal_answer(q, r.get("events")) in (None, "accept", "edit")
        and not effective(q, resp)
    ]
    checks: tuple[tuple[str, Callable[[dict[str, Any]], bool]], ...] = (
        ("a Basis", _missing_basis),
        ("a `Checked against:` line", _missing_checked_against),
    )
    for label, absent in checks:
        ids = [str(q["id"]) for q in live if absent(q)]
        if ids:
            missing.append(f"open questions without {label}: {', '.join(ids)}")
    m = LEDGER_VERSION.search(text)
    wrote: dict[str, Any] = {"ledger": m and m.group(1)}
    if questions:
        wrote["page"] = doc["meta"].get("pluginVersion")
    notes = [
        f"the {where} was written by planning "
        f"{version or 'an unrecorded version'}; running {running}"
        for where, version in wrote.items()
        if version != running
    ]
    not_checked = "the mechanism-tripwire question and whether the assumption sweep ran"
    if a.json:
        print(
            json.dumps(
                {
                    "ok": not missing,
                    "running": running,
                    "missing": missing,
                    "notes": notes,
                    "notChecked": not_checked,
                },
                indent=2,
            )
        )
    else:
        for line in missing:
            print(f"missing: {line}")
        for note in notes:
            print(f"note: {note}")
        print(f"not checked (no file records it): {not_checked}")
    if missing:
        sys.exit(1)


def cmd_validate(d: Path, a: Any) -> None:
    """Both files against the shipped schemas, then the event-log rebuild check; exit 1 on the first error."""
    checks: tuple[tuple[str, str, dict[str, Any]], ...] = (
        ("questions.json", "questions", {"questions": []}),
        ("responses.json", "responses", EMPTY_RESPONSES),
    )

    def fail(message: str) -> None:
        if a.json:
            print(json.dumps({"valid": False, "error": message}, indent=2))
            sys.exit(1)
        sys.exit(message)

    for name, schema_name, default in checks:
        doc = load_json(d / name, default)
        err: str | None = cast(
            str | None, _schema_mod.first_error(doc, _schema_mod.load(schema_name))
        )
        if err:
            fail(f"{name}: {err}")
    r: dict[str, Any] = cast(
        dict[str, Any], load_json(d / "responses.json", EMPTY_RESPONSES)
    )
    responses, history = cast(
        tuple[dict[str, Any], dict[str, Any]],
        rebuild_responses(r.get("events", [])),
    )
    for label, derived, stored in (
        ("responses", responses, cast(dict[str, Any], r.get("responses", {}))),
        ("history", history, cast(dict[str, Any], r.get("history", {}))),
    ):
        if derived != stored:
            ids = sorted(
                k for k in set(derived) | set(stored) if derived.get(k) != stored.get(k)
            )
            fail(
                f"responses.json: rebuild mismatch in {label} for {', '.join(ids)}: "
                "the stored view differs from the one derived from events"
            )
    if a.json:
        print(
            json.dumps(
                {
                    "valid": True,
                    "files": ["questions.json", "responses.json"],
                    "rebuildMatches": True,
                },
                indent=2,
            )
        )
        return
    print("valid: questions.json, responses.json; rebuild from events matches")
