"""Ledger export, sync, check, claim, edit, and seed commands for the planning surface."""

from __future__ import annotations

import json
import re
import shutil
import subprocess
import sys
import time
from collections.abc import Callable, Sequence
from pathlib import Path
from typing import Any, cast

HERE = Path(__file__).resolve().parent
sys.dont_write_bytecode = True
if str(HERE) not in sys.path:
    sys.path.insert(0, str(HERE))

import exporters as _exporters  # noqa: E402
import interview_server as _server  # noqa: E402
from round_store import (  # noqa: E402
    EXIT_LEDGER_DIFFERS,
    TEXT_CAP,
    capped_text,
    find,
    load,
    log_activity,
    now,
    read_input,
    replace_text,
    save,
    sidecar_lock,
    warn,
    write_text,
)

exporters: Any = _exporters
_server_mod: Any = _server
LINE_CAP: int = cast(int, _server_mod.LINE_CAP)


def cmd_export(d: Path, a: Any) -> None:
    if a.what == "brief":
        ledger = read_input(a.ledger, "ledger") if a.ledger else None
        text: str = cast(str, exporters.export_brief(d, ledger))
        if a.into and Path(a.into).exists():
            plan = read_input(a.into, "plan", newline="")
            merged: str = cast(str, exporters.merge_brief(plan, text, a.into))
            tmp = Path(f"{a.into}.tmp")
            tmp.write_text(merged, encoding="utf-8", newline="")
            tmp.replace(a.into)
            print(f"replaced the ## Brief section of {a.into}")
            return
    else:
        text = cast(str, exporters.export_report(d))
    out = getattr(a, "into", None) or a.out
    write_text(out, text)
    print(f"wrote {out}")


def report_notes(notes: Sequence[tuple[str, str]], kinds: Sequence[str]) -> None:
    """Print the merge notes of the given kinds; exit 6 when any is a change or a conflict."""
    shown = [(k, line) for k, line in notes if k in kinds]
    for _, line in shown:
        print(line)
    if any(k != "kept" for k, _ in shown):
        sys.exit(EXIT_LEDGER_DIFFERS)


def last_recap_path(ledger: str | Path) -> Path:
    return Path(ledger).with_suffix(".last-recap.json")


def read_last_recap(path: Path) -> dict[str, str] | None:
    if not path.exists():
        return None
    try:
        rows: Any = json.loads(path.read_text(encoding="utf-8"))["rows"]
        if isinstance(rows, dict) and all(
            isinstance(v, str) for v in cast(dict[Any, Any], rows).values()
        ):
            return cast(dict[str, str], rows)
    except (OSError, ValueError, KeyError, TypeError):
        warn(f"cannot read the last recap {path}; listing every row")
        return None
    warn(f"cannot read the last recap {path}; listing every row")
    return None


def _export_recap(d: Path | None, a: Any, text: str | None) -> None:
    if d is None:
        exporters.check_ledger(text, a.ledger)
    state = last_recap_path(a.ledger) if a.ledger else None
    saved = read_last_recap(state) if state and (a.changed or d is None) else None
    recap, fits = cast(
        tuple[str, bool],
        exporters.confirmation_recap(d, TEXT_CAP, text, saved, ledger=a.ledger),
    )
    write_text(a.out, recap)
    print(f"wrote {a.out}")
    if not fits:
        sys.exit(
            f"refused: the compact recap is {len(recap)} characters; the restate cap is "
            f"{TEXT_CAP}"
        )
    if state:
        rows = exporters.recap_rows(d, text)
        rows = (
            exporters.first_recap_state(saved, rows)
            if d is None
            else exporters.recap_state(rows)
        )
        write_text(
            state, json.dumps({"rows": rows}, indent=2, ensure_ascii=False) + "\n"
        )
    if d is not None and text is not None:
        report_notes(exporters.merged_register(d, text)[2], ("conflict",))


def cmd_export_ledger(d: Path | None, a: Any) -> None:
    if a.diff and (a.recap or a.changed):
        sys.exit(
            "export-ledger --diff writes nothing, so it takes no --recap or --changed"
        )
    if a.diff:
        text = read_input(a.diff, "ledger")
        report_notes(
            exporters.merged_register(d, text)[2], ("change", "conflict", "kept")
        )
        print(f"no change to {a.diff}")
        return
    if not a.out:
        sys.exit("export-ledger needs --out (or --diff LEDGER)")
    if a.changed and not (a.recap and a.ledger):
        sys.exit("export-ledger --changed needs --recap and --ledger")
    text = read_input(a.ledger, "ledger") if a.ledger else None
    if a.recap:
        _export_recap(d, a, text)
        return
    write_text(a.out, exporters.export_ledger(d, text, a.ledger))
    print(f"wrote {a.out}")
    if text is not None:
        report_notes(exporters.merged_register(d, text)[2], ("conflict",))


def record_ledger_sync(
    d: Path, doc: dict[str, Any], ledger: str | Path, force: bool = False
) -> tuple[list[str], list[str], bool]:
    notes: list[tuple[str, str]] = cast(
        list[tuple[str, str]],
        exporters.merged_register(d, read_input(ledger, "ledger"))[2],
    )
    drift = [line for kind, line in notes if kind in ("change", "conflict")]
    leads = (re.match(r"Q\d+\b", line) for line in drift)
    rows = list(dict.fromkeys(m.group() if m else "order" for m in leads))
    was: dict[str, Any] = cast(dict[str, Any], doc["meta"].get("ledgerSync") or {})
    if not force and was.get("rows") == rows and was.get("rev") == doc["rev"]:
        return drift, rows, False
    if rows and was.get("rows") != rows:
        log_activity(
            doc,
            capped_text(
                f"Ledger out of sync, {len(rows)} "
                f"{'row' if len(rows) == 1 else 'rows'}: {drift[0]}",
                LINE_CAP,
            ),
            [],
        )
    doc["meta"]["ledgerSync"] = {"rev": int(doc["rev"]) + 1, "rows": rows}
    return drift, rows, True


def cmd_ledger_check(d: Path, a: Any) -> None:
    """Compare the page with --ledger, else the ledger the last sync-ledger wrote, else the one the
    page was seeded from, and record the result in meta.ledgerSync; exit 6 when any row disagrees."""
    with sidecar_lock(d):
        doc = load(d)
        meta: dict[str, Any] = cast(dict[str, Any], doc["meta"])
        seeded: dict[str, Any] = cast(dict[str, Any], meta.get("seededFrom") or {})
        ledger: str | Path | None = cast(
            str | Path | None,
            a.ledger or meta.get("syncedLedger") or seeded.get("ledger"),
        )
        if not ledger:
            print(
                "no ledger to check: the page was not seeded from one or synced to one"
            )
            return
        drift, rows, changed = record_ledger_sync(d, doc, ledger)
        if changed:
            save(d, doc)
    for line in drift:
        print(line)
    print(
        f"{len(rows)} rows out of sync with {ledger}"
        if rows
        else f"ledger in sync, rev {doc['rev']}"
    )
    if rows:
        sys.exit(EXIT_LEDGER_DIFFERS)


def write_synced_ledger(d: Path, ledger: str | Path) -> list[tuple[str, str]]:
    path = Path(ledger)
    text, notes = cast(
        tuple[str, list[tuple[str, str]]],
        exporters.sync_ledger(d, read_input(path, "ledger", newline=""), ledger),
    )
    replace_text(path, text, "sync")
    print(f"synced the register rows of {ledger}")
    return notes


def record_synced_ledger(d: Path, ledger: str | Path) -> None:
    with sidecar_lock(d):
        doc = load(d)
        path = str(Path(ledger).resolve())
        renamed = doc["meta"].get("syncedLedger") != path
        doc["meta"]["syncedLedger"] = path
        if record_ledger_sync(d, doc, ledger, force=renamed)[2]:
            save(d, doc)


def cmd_sync_ledger(d: Path, a: Any) -> None:
    notes = write_synced_ledger(d, a.ledger)
    record_synced_ledger(d, a.ledger)
    report_notes(notes, ("conflict",))


def edit_ledger(a: Any, edit: Callable[[str, str], str]) -> None:
    path = Path(a.ledger)
    text: str = cast(str, read_input(path, "ledger", newline=""))
    new = edit(text, str(path))
    stamp = time.strftime("%Y%m%dT%H%M%SZ", time.gmtime())
    backup, n = path.with_name(f"{path.name}.{stamp}.bak"), 1
    while backup.exists():
        backup, n = path.with_name(f"{path.name}.{stamp}-{n}.bak"), n + 1
    shutil.copyfile(path, backup)
    replace_text(path, new, "edit")
    print(f"updated {a.qid} in {path} (backup {backup})")
    check = HERE.parent / "scripts" / "check-open-questions.sh"
    bash = shutil.which("bash") or "bash"
    try:
        r = subprocess.run(  # noqa: S603
            [bash, str(check), "--ledger", str(path)],
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="replace",
            check=False,
        )
    except OSError as e:
        print(f"check-open-questions.sh did not run: {e}", file=sys.stderr)
        return
    print(r.stdout.strip() or f"check-open-questions.sh exit {r.returncode}")
    if r.stderr.strip():
        print(r.stderr.strip(), file=sys.stderr)


def cmd_supersede(_d: Path | None, a: Any) -> None:
    proposes = str(read_input(a.proposes_file, "proposal file")).strip()
    edit_ledger(
        a,
        lambda text, where: cast(
            str, exporters.supersede_row(text, a.qid, proposes, where)
        ),
    )


def cmd_resolve(_d: Path | None, a: Any) -> None:
    note = str(read_input(a.note_file, "note file")).strip() if a.note_file else None
    edit_ledger(
        a,
        lambda text, where: cast(
            str, exporters.resolve_row(text, a.qid, a.how, note, where)
        ),
    )


def cmd_reopen(_d: Path | None, a: Any) -> None:
    if a.rechecked:
        if a.qid or a.round is not None or a.fact_file:
            sys.exit(
                "refused: --rechecked takes the rows to clear and --ledger, nothing else"
            )
        a.qid = ", ".join(a.rechecked)
        edit_ledger(
            a,
            lambda text, where: cast(
                str, exporters.clear_recheck(text, a.rechecked, where)
            ),
        )
        return
    if not a.qid or a.round is None or not a.fact_file:
        sys.exit(
            "refused: reopen needs Q<N>, --round and --fact-file, or --rechecked Q<N>..."
        )
    if a.round < 1:
        sys.exit(f"refused: --round must be 1 or more, not {a.round}")
    fact: str = cast(str, read_input(a.fact_file, "fact file"))
    marked: list[str] = []

    def edit(text: str, where: str) -> str:
        new, ids = cast(
            tuple[str, list[str]],
            exporters.reopen_row(text, a.qid, a.round, fact, where),
        )
        marked.extend(ids)
        return new

    edit_ledger(a, edit)
    for qid in marked:
        print(f"marked {qid}")


def cmd_import_ledger(d: Path, a: Any) -> None:
    text = read_input(a.ledger, "ledger")
    with sidecar_lock(d):
        doc = load(d)
        if doc["questions"]:
            sys.exit(
                f"refused: {d / 'questions.json'} already has questions; import seeds a new session"
            )
        exporters.import_ledger(doc, text, str(Path(a.ledger).resolve()), now())
        save(d, doc, doc["questions"])
    n = len(doc["questions"])
    print(
        f"seeded {n} question{'' if n == 1 else 's'} from {a.ledger} (rev {doc['rev']})"
    )


def cmd_repair_rounds(d: Path, _a: Any) -> None:
    """Rewrite each seeded question's round to the one its ledger round cell reads as; nothing else changes."""
    with sidecar_lock(d):
        doc = load(d)
        drift: list[tuple[str, Any, Any, Any]] = cast(
            list[tuple[str, Any, Any, Any]], exporters.round_drift(doc)
        )
        if not drift:
            print("no round drift")
            return
        for qid, _, parsed, _ in drift:
            find(doc, qid)["round"] = parsed
        save(d, doc, [find(doc, qid) for qid, *_ in drift])
    for qid, stored, parsed, _ in drift:
        print(f"{qid}: round {stored} -> {parsed}")
    print(f"repaired {len(drift)} rounds (rev {doc['rev']})")
