"""Record keeper for /performance:go-faster: every read and write of its data folder.

The sweeper agent has no Write tool, so each file go-faster keeps is written here, under the data
folder passed as a literal argument. Subcommands:

    run-start --data <dir> --session <id> --mode attended|unattended --session-evidence true|false
                                        create runs/<UTC-stamp>/findings.json, print the run dir
    add --run <run-dir> [--json <text>] append the finding(s) passed in --json, else on stdin;
                                        refuse any that break a rule, including a citation whose
                                        as_of is not the run's date
    finish --run <run-dir> [--sources-file F] [--redact-identifiers LIST]
                                        validate the whole run, write report.md, print its path
    validate <findings.json>            exit 1 naming each rule a finding breaks
    rank <findings.json>                one `<section>\t<id>` line per finding, in report order
    render <findings.json> [--sources-file F] [--redact-identifiers LIST]
                                        the markdown report
    lint-catalog [--repo-dir <dir>] <dir|file>...
                                        exit 1 naming each catalog row that breaks the grammar
    lock acquire|heartbeat|release|status --data <dir> --session <id>
    adopt --data <dir> --session <id> --findings <findings.json> --id <id> --route-taken <route>
    adopted --data <dir> --session <id> this session's adoptions, one JSON object per line
    compare --data <dir> --findings <findings.json> --id <id>
    transcript-counts <transcript.jsonl>
    stop-hook-timing <transcript.jsonl> per-hook Stop durations from stop_hook_summary records
    status-timing --data <dir> [--runs N] [--repo-dir <dir>]
                                        time git status in a repository via trace2
    ci-timing --repo OWNER/REPO [--repo-dir <dir>] [--window-hours H] [--now T] [--runs N] [--top K] [--job-runs M]
                                        list up to N completed runs (default 1000) created in
                                        the last H hours (default 24), rank workflows by their
                                        summed run minutes, fetch jobs for the M newest
                                        successful runs (default 10) of the K costliest
                                        (default 5), print per workflow its cost, outcomes,
                                        queue wait, run length, slowest step and jobs, test
                                        steps and re-runs as JSON
    pr-timing [--limit N] [--repo-dir <dir>]
                                        list N merged PRs (default 20), print open to first
                                        review, open to merge and PR size as JSON
    permission-counts [--repo-dir <dir>] --file <path>...
                                        per settings file: status (read, missing, invalid or
                                        unreadable) and, when read, its ask and deny rule counts;
                                        nothing else from the file is printed

The report render prints and finish writes is published output: it passes through the publish
redactor (`lib/publish.py` over `--sources-file` and `--redact-identifiers`), and when that fails
closed nothing is printed or written and the exit is 2.

A run's date is the UTC date of the started_at that run-start writes: a citation is outside advice
re-read in this run, so add, finish, validate and adopt refuse one with any other as_of. A findings
file with no started_at gets the format check only. A run-start whose findings.json already exists
exits 3 like any other denied write.

ci-timing and pr-timing run gh with the caller's environment (GH_CONFIG_DIR included), keep its
output in memory and write nothing to disk. Each number is an object with value, unit, samples
and command, the gh line(s) to cite; value is null when samples is 0, and excluded counts the
items left out because a timestamp it needs is missing or unparsable. Skipped jobs and steps
count toward no queue wait or step duration. Median: the middle of the sorted samples; with an
even count, the mean of the two middle ones. A gh call that fails, is missing, or prints
something other than JSON exits 1 with one line naming the call. A job or step name is the
repository's own text, a fork's included, so it leaves as one code span of at most 60 characters,
whitespace collapsed and backticks turned to quotes.

ci-timing ranks workflows by cost before it times any: run_minutes is the sum, over every listed
run of the workflow whatever its outcome, of updatedAt minus startedAt (wall minutes, not billed
minutes; excluded counts runs without both). cost_ranking lists every workflow listed, costliest
first (then most runs, then name), and window gives the hours asked, since (the --created bound
sent), covered_from (the oldest createdAt listed) and truncated (the list reached --runs, so the
runs cover less than the window). workflows holds the --top costliest, in that order: its name (a
code span, like a job name), runs_listed, run_minutes, outcomes (conclusion to count) and re-runs
over every run of it listed, runs_excluded (its successful runs with no parseable createdAt), and
runs_timed plus the job and step numbers over its newest successful runs only. slowest_jobs holds
its three jobs (matrix legs apart, by name) with the longest median completed_at minus started_at,
each with max_ms and, when a file under .github/workflows in this checkout carries the workflow's
name (or is its path) and declares a literal job-level timeout-minutes for that job,
timeout_minutes, timeout_source and headroom_ms (the timeout minus max_ms); otherwise those three
are null. A job matches a declared job by its name (its id when it has no name), plus " (...)" for
a matrix leg; an expression in a name matches any text, and the literal text around it must match.
A job two declared jobs with different timeouts both match gets null. --now (ISO 8601, default
the clock) ends the window, so a test can fix it. A
failed, cancelled or skipped run stops early, so its length is not a CI run's length, and a
median across workflows describes no one pipeline. A workflow with no successful run listed has
samples 0 in every timed number.

transcript-counts describes the session's work before the latest go-faster invocation (the slash
command, or a Skill call to go-faster), never the invocation's own setup calls: per-tool calls,
errors and wait_ms, repeated_reads, repeated_commands, skills, tokens, typed_turns, elapsed_ms
(first to last record before the invocation) and subagents (those started before it). A tool call
made before the invocation keeps its wait even when its result lands after it. A tool's wait_ms is
the wall-clock union of its calls' use-to-result spans, so parallel calls count once. With no invocation,
everything counts. records and bad_lines count the whole file. A repeated command is keyed by its
full text but shown with secret-shaped values (credential headers, Bearer values, token or password
variables, flags and arguments, URL credentials, signed-URL signatures, known token prefixes)
replaced by *** and backticks by quotes, cut to 60 characters; a shown text that differs from the
command ends in " #" and the first 8 hex digits of the redacted text's SHA-256. Repeats that show
alike add up. Repeated file paths are shown the same way, without the cut or tag. A Read is keyed by
its path plus any offset, limit or pages it set, so paged reads of one file are not repeats. A call
repeats an earlier one only when its arguments and its result are both identical: a different
result means its input changed. A read of a background task's output file (tasks/<id>.output),
by Read or by a command naming it, is never a repeat. Identical calls where any result is missing
from the transcript go to unverified_repeated_reads and unverified_repeated_commands instead, since
a change between them cannot be ruled out.

transcript-counts adds a workflows block only when the Workflow tool started an agent before the
invocation (subagents/workflows/wf_*/agent-*.jsonl, the same start rule as subagents); otherwise
the output has no workflows key. The block holds agents, by_workflow (per wf_* directory: agents,
results, the journal.jsonl records of type result, and wall_ms, earliest to latest timestamp across
its agents' transcripts, null when none has one, since journal records carry no timestamps), tools
(the main session's per-tool rules, over the workflow agents' calls made before the invocation) and
repeated_commands: each Bash command, by full text, run more than once across those calls, shown as
repeated commands are (repeats that show alike add up), with runs, samples (runs with a timed
result), p50_ms and p95_ms (null below 2 and 20 samples), max_ms, and peak, the most runs of it
open at one instant (at least 1); max_ms and peak are null with no sample. They are listed slowest
first by p95, then p50, then max.

stop-hook-timing reads the `stop_hook_summary` records of a transcript, the whole file, and from
each only its `hookInfos` entries (`command` and `durationMs`); it skips every other record. An
entry with a non-negative `durationMs` is a timed sample; one without is counted under `untimed`
and never ranked. Per hook it prints `samples`, `max_ms`, and `p50_ms` and `p95_ms` by linear
interpolation, each null below the sample count the percentile needs (2 and 20). `records`
counts the summary records read. Hooks are shown as repeated commands are, sorted slowest first
by p95, then p50, then max. The record carries no async flag and the config is not read, so which
hooks block is the caller's assumption: `untimed` is not known to be the background hooks, and a
timed hook is not known to block.

Field names are the finding record in agents/go-faster-sweeper.md. Exit 0 is success, 1 a refusal
the caller acts on (an invalid finding, a held lock, a failed gh call), 2 a usage or input error,
3 a file in the data folder that cannot be written or removed, by any subcommand (one stderr line:
cannot write <path>: <error>).
"""

from __future__ import annotations

import argparse
import hashlib
import json
import os
import re
import shlex
import shutil
import subprocess
import sys
import time
from collections.abc import Callable, Iterator, Sequence
from contextlib import contextmanager
from datetime import datetime, timezone
from pathlib import Path
from types import ModuleType
from typing import Any, NamedTuple, NoReturn

AREAS = (
    "session-work",
    "how-you-work",
    "skills",
    "orchestration",
    "instructions",
    "hooks",
    "plugins-startup",
    "model-cache",
    "permissions",
    "gates",
    "ci-cd",
    "pr-review",
    "git",
    "bash-windows",
    "machine",
    "tests",
)
STATUSES = ("measured", "candidate", "flag-only", "not-checked")
TIERS = ("E1", "E2", "E3", "E4")
UNITS = ("elapsed-ms", "wait-ms", "turns", "tokens", "ci-minutes", "count")
REASON_CODES = (
    "no-data",
    "owner-unavailable",
    "needs-elevation",
    "needs-setting",
    "auth-gap",
    "refused-by-guard",
)
HORIZONS = ("now", "later")
ROUTES = ("performance-chain", "next-run")
CONFIDENCES = ("HIGH", "MEDIUM", "LOW", "judgment")
SOURCE_KINDS = ("session-count", "repo-count", "cited")
LOWERING = ("lower-verification", "lower-effort", "lower-model")
EFFECTS = (
    "none",
    "fewer-checks",
    "drops-check",
    *LOWERING,
    "loosens-guard",
    "delegation",
    "parallelism",
    "batching",
)
DATE_RE = re.compile(r"^\d{4}-\d{2}-\d{2}$")
ID_RE = re.compile(r"[a-z0-9][a-z0-9-]{0,63}")
OVERENGINEERING = "/overengineering:audit"


def die(message: str) -> NoReturn:
    print(f"error: {message}", file=sys.stderr)
    sys.exit(2)


def load(path: str) -> dict:
    try:
        doc = json.loads(Path(path).read_text(encoding="utf-8"))
    except (OSError, ValueError) as exc:
        die(f"cannot read {path}: {exc}")
    if not isinstance(doc, dict) or not isinstance(doc.get("findings"), list):
        die(f"{path}: want an object with a findings array")
    return doc


def run_date(doc: dict) -> str | None:
    date = str(doc.get("started_at") or "")[:10]
    return date if DATE_RE.match(date) else None


def filled(value: object) -> bool:
    return isinstance(value, str) and bool(value)


def is_number(value: object) -> bool:
    return isinstance(value, (int, float)) and not isinstance(value, bool)


class _FindingChecks:
    def __init__(self, fid: str) -> None:
        self.fid = fid
        self.errors: list[str] = []

    def need(self, cond: object, what: str) -> None:
        if not cond:
            self.errors.append(f"{self.fid}: {what}")

    def need_in(self, value: object, choices: tuple[str, ...], what: str) -> None:
        self.need(value in choices, f"{what} must be one of {', '.join(choices)}")


def _check_finding_status(f: dict[str, Any], check: _FindingChecks) -> None:
    for field in ("id", "key", "area", "title", "status"):
        check.need(filled(f.get(field)), f"{field} required")
    check.need(
        isinstance(f.get("id"), str) and ID_RE.fullmatch(f["id"]),
        f"id must match {ID_RE.pattern}",
    )
    check.need_in(f.get("area"), AREAS, "area")
    status = f.get("status")
    check.need_in(status, STATUSES, "status")
    if status in ("flag-only", "not-checked"):
        check.need(filled(f.get("reason")), "reason required")
    if status == "not-checked":
        check.need_in(f.get("reason_code"), REASON_CODES, "reason_code")
    if status in ("measured", "candidate"):
        check.need_in(f.get("tier"), TIERS, "tier")
        check.need_in(f.get("unit"), UNITS, "unit")
        check.need(filled(f.get("command")), "command required")
        check.need(filled(f.get("fix_owner")), "fix_owner required")
        check.need_in(f.get("horizon"), HORIZONS, "horizon")
        check.need_in(f.get("route"), ROUTES, "route")
    if status == "measured":
        check.need(is_number(f.get("value")), "value must be a number")
        check.need(isinstance(f.get("conditions"), dict), "conditions required")
    if f.get("fix_owner") == "steps-for-you":
        steps = f.get("fix_steps")
        check.need(
            isinstance(steps, list) and steps and all(map(filled, steps)),
            "fix_steps required",
        )


def _check_finding_effect_and_horizon(f: dict[str, Any], check: _FindingChecks) -> None:
    status = f.get("status")
    effect = f.get("effect")
    if effect is not None:
        check.need_in(effect, EFFECTS, "effect")
    if effect in ("fewer-checks", "drops-check"):
        check.need(filled(f.get("guard_metric")), "guard_metric required")
    if effect == "drops-check":
        check.need(
            f.get("fix_owner") == OVERENGINEERING,
            f"drops-check findings route to {OVERENGINEERING}",
        )
    if effect == "loosens-guard":
        check.need(status == "flag-only", "loosens-guard is flag-only")
    if f.get("horizon") == "now" and status != "flag-only":
        check.need(status == "measured", "horizon now needs a measured finding")
        check.need(f.get("tier") in ("E1", "E2"), "horizon now needs tier E1 or E2")
        check.need(filled(f.get("guard_metric")), "horizon now needs guard_metric")
        check.need(filled(f.get("revert_if")), "horizon now needs revert_if")
        confidence = f.get("confidence")
        check.need(
            confidence == "HIGH",
            "horizon now needs confidence HIGH"
            if confidence is None
            else f"horizon now cannot rest on a {confidence} row",
        )
        check.need(filled(effect), "horizon now needs an effect")
        check.need(effect not in LOWERING, f"{effect} is flag-only")
        check.need(
            effect != "drops-check",
            f"drops-check cannot be horizon now; it goes to {OVERENGINEERING}",
        )
        check.need(
            not f.get("conflicts_instruction"),
            "a change that conflicts with a loaded instruction is flag-only",
        )
    if "confidence" in f:
        check.need_in(f["confidence"], CONFIDENCES, "confidence")


def _check_finding_evidence(
    f: dict[str, Any], run_day: str | None, check: _FindingChecks
) -> None:
    size = f.get("expected_size")
    if f.get("status") == "candidate" and size is not None:
        size_map: dict[str, Any] = size if isinstance(size, dict) else {}
        check.need(
            is_number(size_map.get("count")), "expected_size count must be a number"
        )
        check.need_in(
            size_map.get("source_kind"), SOURCE_KINDS, "expected_size source_kind"
        )
        check.need(filled(size_map.get("source")), "expected_size source required")
    for raw_c in f.get("citations") or []:
        c: dict[str, Any] = raw_c if isinstance(raw_c, dict) else {}
        check.need(
            isinstance(c.get("url"), str) and c["url"].startswith("http"),
            "citation url required",
        )
        as_of = c.get("as_of")
        dated = isinstance(as_of, str) and bool(DATE_RE.match(as_of))
        check.need(dated, "citation as_of must be YYYY-MM-DD")
        check.need(
            not dated or run_day is None or as_of == run_day,
            f"citation as_of {as_of} is not this run's date {run_day}",
        )
        check.need(filled(c.get("recheck")), "citation recheck required")


def finding_errors(f: dict, run_day: str | None = None) -> list[str]:
    check = _FindingChecks(str(f.get("id") or "<no id>"))
    _check_finding_status(f, check)
    _check_finding_effect_and_horizon(f, check)
    _check_finding_evidence(f, run_day, check)
    return check.errors


def doc_errors(doc: dict) -> list[str]:
    errors = []
    ids = set()
    day = run_date(doc)
    for f in doc["findings"]:
        if not isinstance(f, dict):
            errors.append("a finding is not an object")
            continue
        errors += finding_errors(f, day)
        if f.get("id") in ids:
            errors.append(f"{f['id']}: duplicate id")
        ids.add(f.get("id"))
    covered = {f.get("area") for f in doc["findings"] if isinstance(f, dict)}
    errors += [f"area not covered: {a}" for a in AREAS if a not in covered]
    return errors


def cmd_validate(args: argparse.Namespace) -> int:
    errors = doc_errors(load(args.file))
    for e in errors:
        print(e)
    return 1 if errors else 0


OTHER_UNITS = tuple(u for u in UNITS if u not in ("elapsed-ms", "wait-ms"))


def section(f: dict) -> tuple[str, int]:
    status = f.get("status")
    if status == "measured":
        if f.get("unit") in ("elapsed-ms", "wait-ms"):
            return "elapsed", 0
        return f"unit:{f.get('unit')}", 1 + OTHER_UNITS.index(f["unit"])
    if status == "candidate":
        size = f.get("expected_size")
        if isinstance(size, dict) and size.get("source_kind") in SOURCE_KINDS:
            return f"candidate:{size['source_kind']}", 10 + SOURCE_KINDS.index(
                size["source_kind"]
            )
        return "candidate:unsized", 20
    return status or "unknown", 30 if status == "flag-only" else 40


def size_of(f: dict) -> float:
    if f.get("status") == "measured":
        return f.get("value") or 0
    size = f.get("expected_size")
    return size.get("count") or 0 if isinstance(size, dict) else 0


def ranked(doc: dict) -> list[tuple[str, dict]]:
    keyed = [(section(f), -size_of(f), i, f) for i, f in enumerate(doc["findings"])]
    keyed.sort(key=lambda k: (k[0][1], k[1], k[2]))
    return [(k[0][0], k[3]) for k in keyed]


def cmd_rank(args: argparse.Namespace) -> int:
    for name, f in ranked(load(args.file)):
        print(f"{name}\t{f['id']}")
    return 0


HEADINGS = {
    "elapsed": "Measured: elapsed time",
    "candidate": "Unmeasured candidates (not confirmed problems)",
    "flag-only": "Flagged for you only (guards and unclassifiable checks)",
    "not-checked": "Not checked",
}


def one_line(text: str) -> str:
    """A finding's report line: text from outside (titles, reasons) cannot open a heading."""
    return " ".join(p for line in text.splitlines() if (p := line.strip()))


def owner(f: dict) -> str:
    if f.get("fix_owner") == "steps-for-you":
        return "steps for you: " + "; ".join(f.get("fix_steps") or [])
    return f.get("fix_owner", "")


def line_for(f: dict) -> str:
    status = f.get("status")
    head = f"- **{f['title']}** ({f['area']}, `{f['id']}`)"
    if status == "measured":
        return (
            f"{head}: {f['value']} {f['unit']}, tier {f['tier']}, horizon {f['horizon']}. "
            f"Reproduce: `{f['command']}`. Fix: {owner(f)}. Route: {f['route']}."
        )
    if status == "candidate":
        size = f.get("expected_size")
        sized = (
            f"{size['count']} ({size['source_kind']}: {size['source']})"
            if isinstance(size, dict)
            else "unsized"
        )
        return f"{head}: tier {f['tier']}, expected size {sized}. Measure first: `{f['command']}`. Fix: {owner(f)}."
    if status == "not-checked":
        return f"- {f['area']}: not checked ({f.get('reason_code')}). {f.get('reason', '')}"
    return f"{head}: {f.get('reason', '')}"


def render(doc: dict) -> str:
    out = ["# go-faster report", ""]
    if not doc.get("session_evidence", True):
        out += ["No session evidence yet: setup scan only.", ""]
    current = None
    for name, f in ranked(doc):
        heading = (
            HEADINGS.get(name.split(":")[0]) or f"Measured: {name.split(':', 1)[1]}"
        )
        if heading != current:
            out += ["", f"## {heading}", ""]
            current = heading
        out.append(one_line(line_for(f)))
    now = [
        f
        for f in doc["findings"]
        if f.get("horizon") == "now" and f.get("status") == "measured"
    ]
    if now:
        out += [
            "",
            "## Adopt now",
            "",
            "Reply per item. Each changes only how this session works.",
            "",
        ]
        for f in now:
            out.append(
                one_line(
                    f"- `{f['id']}` {f['title']}. Guard: {f['guard_metric']}. Revert if: {f['revert_if']}."
                )
            )
    return "\n".join(out) + "\n"


def publisher(args: argparse.Namespace) -> Callable[[str], str]:
    """The publish redactor (the generated shared copy in ../lib); exits 2 when it fails closed."""
    sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "lib"))
    sys.dont_write_bytecode = True
    import publish

    try:
        return publish.publisher(args.sources_file, args.redact_identifiers).redact
    except publish.PublishError as exc:
        die(str(exc))


def cmd_render(args: argparse.Namespace) -> int:
    md_out = publisher(args)
    sys.stdout.write(md_out(render(load(args.file))))
    return 0


def now() -> float:
    """Epoch seconds; GO_FASTER_NOW pins the clock for tests."""
    pinned = os.environ.get("GO_FASTER_NOW")
    return float(pinned) if pinned else time.time()


def iso(epoch: float) -> str:
    return datetime.fromtimestamp(epoch, timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def read_json(path: Path) -> dict | None:
    try:
        held = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return None
    return held if isinstance(held, dict) else None


WRITE_DENIED = 3


def write_denied(path: Path, reason: object) -> NoReturn:
    print(f"cannot write {path}: {reason}", file=sys.stderr)
    sys.exit(WRITE_DENIED)


@contextmanager
def writing(path: Path) -> Iterator[None]:
    """Every write or delete in the data folder runs inside this, so a refusal exits WRITE_DENIED."""
    try:
        yield
    except OSError as exc:
        write_denied(path, exc)


def write_json(path: Path, data: dict, exclusive: bool = False) -> bool:
    """Write data as JSON; with exclusive, only when the file does not exist yet.

    The JSON goes to a sibling temp file first and is published whole: replaced over the old file,
    or, with exclusive, hard-linked into place so an existing file (a held lock) is never
    overwritten. A reader never sees a half-written or empty file. A failed mkdir is checked on its
    own: through a regular file it can raise FileExistsError, which is not a held lock.
    """
    with writing(path):
        path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_name(f".{path.name}.{os.getpid()}.tmp")
    try:
        with writing(path), tmp.open("w", encoding="utf-8", newline="\n") as handle:
            json.dump(data, handle, indent=2)
            handle.write("\n")
        if not exclusive:
            with writing(path):
                tmp.replace(path)
            return True
        try:
            os.link(tmp, path)
        except FileExistsError:
            return False
        except OSError as exc:
            write_denied(path, exc)
        return True
    finally:
        tmp.unlink(missing_ok=True)


def cmd_lock(args: argparse.Namespace) -> int:
    path = Path(args.data) / "run.lock"
    t = now()
    held: dict | None = read_json(path)
    if held is None and path.exists():
        held = {"session_id": "unknown"}
    try:
        age = t - float(held["heartbeat"]) if held else None
    except (KeyError, TypeError, ValueError):
        age = float("inf")
    stale = held is not None and age is not None and age > args.stale_minutes * 60
    mine = held is not None and held.get("session_id") == args.session
    if args.action == "status":
        print(
            "free"
            if held is None
            else f"{'stale' if stale else 'held'} session={held.get('session_id')}"
        )
        return 0
    if args.action == "acquire":
        record = {
            "session_id": args.session,
            "started_at": iso(t),
            "heartbeat": t,
            "invocation": args.invocation,
        }
        if held is not None and not stale:
            print(
                f"in-flight session={held.get('session_id')} started_at={held.get('started_at')} heartbeat_age_s={int(age or 0)}"
            )
            return 1
        if stale:
            with writing(path):
                path.unlink(missing_ok=True)
        if not write_json(path, record, exclusive=True):
            print("in-flight: another run took the lock first")
            return 1
        print(
            f"replaced-stale session={held.get('session_id')}"
            if stale and held
            else "acquired"
        )
        return 0
    if not mine or held is None:
        print(
            f"not held by {args.session}"
            + (f" (held by {held.get('session_id')})" if held else "")
        )
        return 1
    if args.action == "heartbeat":
        held["heartbeat"] = t
        write_json(path, held)
    else:
        with writing(path):
            path.unlink(missing_ok=True)
    print(args.action)
    return 0


def find(doc: dict, fid: str) -> dict | None:
    return next(
        (f for f in doc["findings"] if isinstance(f, dict) and f.get("id") == fid), None
    )


def cmd_adopt(args: argparse.Namespace) -> int:
    doc = load(args.findings)
    f = find(doc, args.id)
    if f is None:
        print(f"no finding {args.id}")
        return 1
    if f.get("status") not in ("measured", "candidate"):
        print(
            f"{args.id} is {f.get('status')}: only measured findings and candidates can be adopted"
        )
        return 1
    errors = finding_errors(f, run_date(doc))
    if errors:
        print("\n".join(errors))
        return 1
    record = {
        "session_id": args.session,
        "adopted_at": iso(now()),
        "id": f["id"],
        "key": f.get("key"),
        "title": f.get("title"),
        "horizon": f.get("horizon"),
        "guard_metric": f.get("guard_metric"),
        "revert_if": f.get("revert_if"),
        "route_suggested": f.get("route"),
        "route_taken": args.route_taken,
        "route_overridden": args.route_taken != f.get("route"),
    }
    path = Path(args.data) / "adopted.jsonl"
    with writing(path):
        path.parent.mkdir(parents=True, exist_ok=True)
        with path.open("a", encoding="utf-8", newline="\n") as handle:
            handle.write(json.dumps(record) + "\n")
    print(f"adopted {f['id']}")
    return 0


def cmd_adopted(args: argparse.Namespace) -> int:
    path = Path(args.data) / "adopted.jsonl"
    if not path.exists():
        return 0
    for line in path.read_text(encoding="utf-8").splitlines():
        try:
            record = json.loads(line)
        except ValueError:
            continue
        if isinstance(record, dict) and record.get("session_id") == args.session:
            print(json.dumps(record))
    return 0


CATALOG_COLUMNS = (
    "class",
    "area",
    "cause",
    "measure",
    "remedy",
    "accuracy_guard",
    "fix_owner",
    "confidence",
    "candidate_only",
    "pointer",
    "as_of",
    "recheck_trigger",
)


def cells(line: str) -> list[str]:
    """A markdown table row's cells, honoring escaped pipes."""
    parts = re.split(r"(?<!\\)\|", line.strip())
    return [p.strip().replace("\\|", "|") for p in parts[1:-1]]


def _catalog_row_errors(header: list[str], row: list[str], source: str) -> list[str]:
    r = dict(zip(header, row, strict=False))
    where = f"{source}: {r.get('class') or '<no class>'}"
    if len(row) != len(header):
        return [f"{where}: want {len(header)} cells, got {len(row)}"]
    errors: list[str] = []
    confidence = r["confidence"]
    if confidence not in CONFIDENCES:
        errors.append(f"{where}: confidence must be one of {', '.join(CONFIDENCES)}")
    elif confidence != "HIGH" and r["candidate_only"] != "yes":
        errors.append(f"{where}: a {confidence} row must be candidate_only yes")
    if r["candidate_only"] not in ("yes", "no"):
        errors.append(f"{where}: candidate_only must be yes or no")
    if not r["pointer"].startswith("http"):
        errors.append(f"{where}: pointer must be a URL")
    if not DATE_RE.match(r["as_of"]):
        errors.append(f"{where}: as_of must be YYYY-MM-DD")
    errors.extend(
        f"{where}: {field} required"
        for field in ("class", "area", "recheck_trigger")
        if not r[field]
    )
    unknown = [a for a in r["area"].split(", ") if a not in AREAS]
    if r["area"] and r["area"] != "all" and unknown:
        errors.append(f"{where}: unknown area {', '.join(unknown)}")
    return errors


def catalog_errors(path: Path) -> tuple[int, list[str]]:
    rows, errors, header = 0, [], None
    for n, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
        if not line.lstrip().startswith("|"):
            header = None
            continue
        row = cells(line)
        if tuple(row) == CATALOG_COLUMNS:
            header = row
            continue
        if header is None or all(set(c) <= set("-: ") for c in row):
            continue
        rows += 1
        errors.extend(_catalog_row_errors(header, row, f"{path.name}:{n}"))
    return rows, errors


def cmd_lint_catalog(args: argparse.Namespace) -> int:
    repo_dir = resolve_repo_dir(args.repo_dir)
    files = []
    for raw in args.paths:
        target = Path(raw)
        if repo_dir is not None and not target.is_absolute():
            target = repo_dir / target
        files += sorted(target.glob("*.md")) if target.is_dir() else [target]
    total, errors = 0, []
    for path in files:
        rows, errs = catalog_errors(path)
        total += rows
        errors += errs
    if not total:
        errors.append("no catalog rows found under " + ", ".join(args.paths))
    for e in errors:
        print(e)
    return 1 if errors else 0


CONDITION_FIELDS = ("repo", "machine", "harness_version", "model", "workload")


def cmd_compare(args: argparse.Namespace) -> int:
    f = find(load(args.findings), args.id)
    if f is None or f.get("status") != "measured":
        print(f"{args.id}: only a measured finding can be compared")
        return 1
    key = f.get("key") or f["id"]
    path = (
        Path(args.data)
        / "baselines"
        / (re.sub(r"[^A-Za-z0-9._-]", "__", key) + ".json")
    )
    current = {
        "key": key,
        "value": f.get("value"),
        "unit": f.get("unit"),
        "conditions": f.get("conditions") or {},
    }
    base = read_json(path)
    if base is None:
        current["recorded_at"] = iso(now())
        write_json(path, current)
        print(f"baseline-recorded {key}")
        return 0
    differs = ["unit"] if base.get("unit") != current["unit"] else []
    before, after = base.get("conditions") or {}, current["conditions"]
    differs += [
        c for c in CONDITION_FIELDS if not after.get(c) or before.get(c) != after.get(c)
    ]
    if differs:
        complete = all(after.get(c) for c in CONDITION_FIELDS)
        if complete:
            current["recorded_at"] = iso(now())
            write_json(path, current)
        note = "baseline reset" if complete else "baseline kept"
        print(f"cannot-quantify {key}: differs in {', '.join(differs)}; {note}")
        return 0
    delta = current["value"] - base["value"]
    print(
        f"compared {key} before={base['value']} after={current['value']} unit={current['unit']} delta={delta:g}"
    )
    return 0


INVOKED = "<command-name>/performance:go-faster"
TASK_OUTPUT = re.compile(r"(?:^|[/\\\s'\"=])tasks[/\\][^/\\\s'\"]+\.output(?![\w.])")
UNCHANGED = "file_unchanged"


def read_key(args: dict) -> str:
    """A Read as repeats key it: the path and its window, kept apart so no path can pose as one."""
    window = ", ".join(
        f"{name} {args[name]}"
        for name in ("offset", "limit", "pages")
        if args.get(name) is not None
    )
    return json.dumps([args["file_path"], window])


def shown_reads(counts: dict[str, int]) -> dict[str, int]:
    out: dict[str, int] = {}
    for key, n in counts.items():
        if n > 1:
            path, window = json.loads(key)
            label = shown = inert(f"{path} ({window})" if window else path)
            seq = 1
            while label in out:
                seq += 1
                label = f"{shown} #{seq}"
            out[label] = n
    return out


def repeats(
    results: dict[str, list[str | None]],
) -> tuple[dict[str, int], dict[str, int]]:
    same: dict[str, int] = {}
    unknown: dict[str, int] = {}
    for key, digests in results.items():
        if None in digests:
            unknown[key] = len(digests)
            continue
        tally: dict[str | None, int] = {}
        last = None
        for digest in digests:
            digest = last if digest == UNCHANGED and last is not None else digest
            last = digest
            tally[digest] = tally.get(digest, 0) + 1
        same[key] = sum(n for n in tally.values() if n > 1)
    return same, unknown


def parse_ts(value: object) -> float | None:
    if not isinstance(value, str):
        return None
    try:
        return datetime.fromisoformat(value.replace("Z", "+00:00")).timestamp()
    except ValueError:
        return None


SHOWN_MAX = 60
VALUE = r"""("[^"]*"|'[^']*'|\S+)"""
SECRET_WORD = (  # regex fragment matching secret-like key names
    r"(?:key|token|secret|passw(?:or)?d|cookie|auth\w{0,16}|credential)"  # noqa: S105
)
SECRETS = (
    (
        re.compile(rf"(?i)\b([\w-]{{0,32}}{SECRET_WORD}[\w-]{{0,32}}:\s*)[^\"'\n]*"),
        r"\1***",
    ),
    (re.compile(r"(?i)\b(Bearer\s+)\S+"), r"\1***"),
    (
        re.compile(rf"(?i)\b([\w-]{{0,64}}{SECRET_WORD}[\w-]{{0,64}}=)" + VALUE),
        r"\1***",
    ),
    (
        re.compile(
            r"(?i)((?<!\S)--?(?:password|passwd|pass|token|secret|api-?key|private-?key|auth"
            r"|user|u)(?:=|\s+))" + VALUE
        ),
        r"\1***",
    ),
    (re.compile(r"(?<!\S)(-p)(?=\S)\S+"), r"\1***"),
    (re.compile(r"(?<!\S)(-p\s{1,16})(?!-)" + VALUE), r"\1***"),
    (re.compile(r"(?i)(\blogin\b[^|;&\n]{0,100}?\s-p\s+)" + VALUE), r"\1***"),
    (
        re.compile(rf"(?i)\b([\w-]{{0,64}}{SECRET_WORD}[\w-]{{0,64}}\s+)(?!-)" + VALUE),
        r"\1***",
    ),
    (re.compile(r"\b(\w{1,32}://)[^\s\"']*@"), r"\1***@"),
    (re.compile(r"(?i)\b(sig=)[^&\s\"']+"), r"\1***"),
    (
        re.compile(
            r"\b(?:gh[pousr]_\w{10,}|github_pat_\w+|sk-[\w-]{16,}|sk_(?:live|test)_\w+"
            r"|xox[abprs]-[\w-]+|AKIA[0-9A-Z]{16}|AIza[\w-]{20,}|glpat-[\w-]{10,}"
            r"|npm_\w{20,}|eyJ[\w-]+\.[\w-]+(?:\.[\w-]+)?)"
        ),
        "***",
    ),
)


def cut(text: str) -> str:
    return text if len(text) <= SHOWN_MAX else text[: SHOWN_MAX - 3] + "..."


def inert(text: str) -> str:
    """Outside text for a report: one line, and no backtick to break a code span."""
    return one_line(text).replace("`", "'")


def redacted(command: str) -> str:
    for pattern, replacement in SECRETS:
        command = pattern.sub(replacement, command)
    return inert(command)


def tagged(command: str, clean: str) -> str:
    """The redacted text cut, tagged whenever it differs from the command.

    The tag hashes the redacted text, so it cannot confirm a guess at a secret.
    """
    shown = cut(clean)
    if shown == command:
        return command
    return f"{shown} #{hashlib.sha256(clean.encode('utf-8')).hexdigest()[:8]}"


def shown_command(command: str) -> str:
    """A repeated command as reports show it: redacted, cut, and tagged when either applied."""
    return tagged(command, redacted(command))


def merged(counts: dict[str, int], show: Callable[[str], str]) -> dict[str, int]:
    out: dict[str, int] = {}
    for text, n in counts.items():
        if n > 1:
            key = show(text)
            out[key] = out.get(key, 0) + n
    return out


def code_span(name: object) -> str:
    """Outside text (a CI job or step name) as one inert code span."""
    return f"`{cut(' '.join(inert(str(name)).split()))}`"


def union_seconds(spans: list[tuple[float, float]]) -> float:
    total, reach = 0.0, float("-inf")
    for start, end in sorted(spans):
        if end > (low := max(start, reach)):
            total += end - low
            reach = end
    return total


def peak_overlap(spans: list[tuple[float, float]]) -> int:
    events = sorted(
        [(start, 1) for start, _ in spans] + [(end, -1) for _, end in spans]
    )
    peak = depth = 0
    for _, step in events:
        depth += step
        peak = max(peak, depth)
    return max(peak, 1) if spans else 0


def slowest_first(rows: list[dict]) -> None:
    rows.sort(
        key=lambda r: tuple(
            -1 if r[k] is None else r[k] for k in ("p95_ms", "p50_ms", "max_ms")
        ),
        reverse=True,
    )


def agent_calls(records: list[dict]) -> list[dict]:
    calls: dict[str, dict] = {}
    for record in records:
        stamp = parse_ts(record.get("timestamp"))
        message = record.get("message")
        content = message.get("content") if isinstance(message, dict) else None
        for block in content if isinstance(content, list) else []:
            if not isinstance(block, dict):
                continue
            if block.get("type") == "tool_use" and str(block.get("id")) not in calls:
                args = block.get("input")
                calls[str(block.get("id"))] = {
                    "name": str(block.get("name")),
                    "args": args if isinstance(args, dict) else {},
                    "at": stamp,
                }
            elif block.get("type") == "tool_result":
                call = calls.get(str(block.get("tool_use_id")))
                if call is None or "error" in call:
                    continue
                call["error"] = bool(block.get("is_error"))
                if call["at"] is not None and stamp is not None:
                    call["until"] = stamp
    return list(calls.values())


class _WorkflowTotals(NamedTuple):
    tools: dict[str, dict[str, int]]
    waits: dict[str, list[tuple[float, float]]]
    commands: dict[str, dict[str, Any]]


def _record_workflow_calls(
    records: list[dict[str, Any]], cut_at: float | None, totals: _WorkflowTotals
) -> None:
    for call in agent_calls(records):
        if cut_at is not None and call["at"] is not None and call["at"] >= cut_at:
            continue
        name, command = call["name"], call["args"].get("command")
        tool = totals.tools.setdefault(name, {"calls": 0, "errors": 0, "wait_ms": 0})
        tool["calls"] += 1
        tool["errors"] += call.get("error", False)
        span = (call["at"], call["until"]) if "until" in call else None
        if span:
            totals.waits.setdefault(name, []).append(span)
        if (
            name == "Bash"
            and isinstance(command, str)
            and not TASK_OUTPUT.search(command)
        ):
            entry = totals.commands.setdefault(command, {"runs": 0, "spans": []})
            entry["runs"] += 1
            entry["spans"] += [span] if span else []


def _repeated_workflow_commands(
    commands: dict[str, dict[str, Any]],
) -> list[dict[str, Any]]:
    shown_repeats: dict[str, dict[str, Any]] = {}
    for command, entry in commands.items():
        if entry["runs"] > 1:
            pooled = shown_repeats.setdefault(
                shown_command(command), {"runs": 0, "spans": []}
            )
            pooled["runs"] += entry["runs"]
            pooled["spans"] += entry["spans"]
    repeated: list[dict[str, Any]] = []
    for shown, entry in shown_repeats.items():
        ordered = sorted(end - start for start, end in entry["spans"])
        n = len(ordered)
        repeated.append(
            {
                "command": shown,
                "runs": entry["runs"],
                "samples": n,
                "p50_ms": round(percentile(ordered, 50) * 1000)
                if n >= P50_FLOOR
                else None,
                "p95_ms": round(percentile(ordered, 95) * 1000)
                if n >= P95_FLOOR
                else None,
                "max_ms": round(ordered[-1] * 1000) if n else None,
                "peak": peak_overlap(entry["spans"]) if n else None,
            }
        )
    slowest_first(repeated)
    return repeated


def _workflow_summaries(
    tr: ModuleType, runs: dict[str, dict[str, Any]]
) -> dict[str, dict[str, Any]]:
    by_workflow: dict[str, dict[str, Any]] = {}
    for workflow, run in runs.items():
        journal = run["dir"] / "journal.jsonl"
        results = (
            sum(r.get("type") == "result" for r in tr.iter_records(journal))
            if journal.is_file()
            else 0
        )
        wall = run["stamps"]
        by_workflow[inert(workflow)] = {
            "agents": run["agents"],
            "results": results,
            "wall_ms": round((max(wall) - min(wall)) * 1000) if wall else None,
        }
    return by_workflow


def workflow_counts(tr, path: Path, cut_at: float | None) -> dict | None:
    """The Workflow tool's agents that started before cut_at; None when there are none."""
    runs: dict[str, dict[str, Any]] = {}
    totals = _WorkflowTotals(tools={}, waits={}, commands={})
    for agent in tr.iter_workflow_agents(path):
        records = list(tr.iter_records(agent.path))
        stamps = [s for r in records if (s := parse_ts(r.get("timestamp"))) is not None]
        if cut_at is not None and stamps and stamps[0] >= cut_at:
            continue
        run = runs.setdefault(
            agent.workflow, {"agents": 0, "stamps": [], "dir": agent.path.parent}
        )
        run["agents"] += 1
        run["stamps"] += [min(stamps), max(stamps)] if stamps else []
        _record_workflow_calls(records, cut_at, totals)
    if not runs:
        return None
    for name, spans in totals.waits.items():
        totals.tools[name]["wait_ms"] = round(union_seconds(spans) * 1000)
    return {
        "agents": sum(run["agents"] for run in runs.values()),
        "by_workflow": _workflow_summaries(tr, runs),
        "tools": totals.tools,
        "repeated_commands": _repeated_workflow_commands(totals.commands),
    }


def load_transcript_reader() -> ModuleType:
    sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "lib"))
    sys.dont_write_bytecode = True
    import transcript_reader as tr

    return tr


def _record_tool_result(
    calls: dict[str, dict[str, Any]],
    block: dict[str, Any],
    record: dict[str, Any],
    stamp: float | None,
) -> None:
    call = calls.get(str(block.get("tool_use_id")))
    if call is None or "error" in call:
        return
    call["error"] = bool(block.get("is_error"))
    outcome = record.get("toolUseResult")
    if isinstance(outcome, dict) and outcome.get("type") == UNCHANGED:
        call["result"] = UNCHANGED
    elif "content" in block:
        call["result"] = hashlib.sha256(
            json.dumps(block["content"], sort_keys=True).encode("utf-8")
        ).hexdigest()
    if call["at"] is not None and stamp is not None:
        call["until"] = stamp


def _collect_transcript_calls(
    tr: ModuleType, records: list[dict[str, Any]]
) -> tuple[list[dict[str, Any]], int | None]:
    cut_record: int | None = None
    cut_call: int | None = None
    calls: dict[str, dict[str, Any]] = {}
    for i, record in enumerate(records):
        stamp = parse_ts(record.get("timestamp"))
        if record.get("type") == "user" and INVOKED in (tr.user_text(record) or ""):
            cut_record, cut_call = i, len(calls)
        message = record.get("message")
        content = message.get("content") if isinstance(message, dict) else None
        if not isinstance(content, list):
            continue
        for block in content:
            if not isinstance(block, dict):
                continue
            btype = block.get("type")
            if btype == "tool_use" and str(block.get("id")) not in calls:
                name = str(block.get("name"))
                raw_args = block.get("input")
                args: dict[str, Any] = raw_args if isinstance(raw_args, dict) else {}
                if name == "Skill" and str(args.get("skill", "")).endswith("go-faster"):
                    cut_record, cut_call = i, len(calls)
                calls[str(block.get("id"))] = {"name": name, "args": args, "at": stamp}
            elif btype == "tool_result":
                _record_tool_result(calls, block, record, stamp)
    return list(calls.values())[:cut_call], cut_record


class _PriorCallSummary(NamedTuple):
    tools: dict[str, dict[str, int]]
    reads: dict[str, list[str | None]]
    commands: dict[str, list[str | None]]
    skills: dict[str, int]


def _summarize_prior_calls(prior_calls: list[dict[str, Any]]) -> _PriorCallSummary:
    tools: dict[str, dict[str, int]] = {}
    reads: dict[str, list[str | None]] = {}
    commands: dict[str, list[str | None]] = {}
    skills: dict[str, int] = {}
    waits: dict[str, list[tuple[float, float]]] = {}
    for call in prior_calls:
        name, args = call["name"], call["args"]
        tool = tools.setdefault(name, {"calls": 0, "errors": 0, "wait_ms": 0})
        tool["calls"] += 1
        tool["errors"] += call.get("error", False)
        if "until" in call:
            waits.setdefault(name, []).append((call["at"], call["until"]))
        read_path, command = args.get("file_path"), args.get("command")
        if (
            name == "Read"
            and isinstance(read_path, str)
            and not TASK_OUTPUT.search(read_path)
        ):
            reads.setdefault(read_key(args), []).append(call.get("result"))
        if (
            name == "Bash"
            and isinstance(command, str)
            and not TASK_OUTPUT.search(command)
        ):
            commands.setdefault(command, []).append(call.get("result"))
        if name == "Skill" and isinstance(args.get("skill"), str):
            skills[args["skill"]] = skills.get(args["skill"], 0) + 1
    for name, spans in waits.items():
        tools[name]["wait_ms"] = round(union_seconds(spans) * 1000)
    return _PriorCallSummary(tools=tools, reads=reads, commands=commands, skills=skills)


def _subagent_started_before(
    tr: ModuleType, subagent: Path, cut_at: float | None
) -> bool:
    first = next(
        (
            s
            for r in tr.iter_records(subagent)
            if (s := parse_ts(r.get("timestamp"))) is not None
        ),
        None,
    )
    return cut_at is None or first is None or first < cut_at


def transcript_counts(path: Path) -> dict:
    tr = load_transcript_reader()
    stats: dict[str, int] = {}
    records = list(tr.iter_records(path, stats))
    prior_calls, cut_record = _collect_transcript_calls(tr, records)
    prior = records[:cut_record]
    summary = _summarize_prior_calls(prior_calls)
    same_reads, unknown_reads = repeats(summary.reads)
    same_commands, unknown_commands = repeats(summary.commands)
    ledger = tr.UsageLedger()
    for record in prior:
        ledger.add(record)
    stamps = [s for r in prior if (s := parse_ts(r.get("timestamp"))) is not None]
    cut_at = (
        None if cut_record is None else parse_ts(records[cut_record].get("timestamp"))
    )
    counts = {
        "records": stats.get("records", 0),
        "bad_lines": stats.get("bad_lines", 0),
        "elapsed_ms": round((max(stamps) - min(stamps)) * 1000) if stamps else 0,
        "typed_turns": sum(tr.is_typed_turn(r) for r in prior),
        "work_before_invocation": len(prior_calls),
        "tokens": ledger.totals(),
        "tools": summary.tools,
        "repeated_reads": shown_reads(same_reads),
        "repeated_commands": merged(same_commands, shown_command),
        "unverified_repeated_reads": shown_reads(unknown_reads),
        "unverified_repeated_commands": merged(unknown_commands, shown_command),
        "skills": summary.skills,
        "subagents": sum(
            _subagent_started_before(tr, s.path, cut_at)
            for s in tr.iter_subagents(path)
        ),
    }
    workflows = workflow_counts(tr, path, cut_at)
    if workflows is not None:
        counts["workflows"] = workflows
    return counts


def print_transcript_report(file: str, build: Callable[[Path], dict]) -> int:
    path = Path(file)
    if not path.is_file():
        die(f"no transcript at {path}")
    print(json.dumps(build(path), indent=2, sort_keys=True))
    return 0


def cmd_transcript_counts(args: argparse.Namespace) -> int:
    return print_transcript_report(args.file, transcript_counts)


STOP_SUMMARY = "stop_hook_summary"
P50_FLOOR, P95_FLOOR = 2, 20
URL_PATH = re.compile(r"\b(\w{1,32}://[^/\s\"']{1,253})/[^\s\"']*")
HOOK_INPUT_MAX = 4096


def hook_label(command: str) -> str:
    """shown_command's contract with URL paths also redacted: tagged whenever it differs."""
    return tagged(command, redacted(URL_PATH.sub(r"\1/***", command[:HOOK_INPUT_MAX])))


def percentile(ordered: list[float], p: float) -> float:
    k = (len(ordered) - 1) * p / 100
    low = int(k)
    high = min(low + 1, len(ordered) - 1)
    return ordered[low] + (ordered[high] - ordered[low]) * (k - low)


def stop_hook_timing(path: Path) -> dict:
    tr = load_transcript_reader()
    records = 0
    timed: dict[str, list[float]] = {}
    untimed: dict[str, int] = {}
    for record in tr.iter_records(path):
        if record.get("subtype") != STOP_SUMMARY:
            continue
        records += 1
        infos = record.get("hookInfos")
        for info in infos if isinstance(infos, list) else []:
            if not isinstance(info, dict):
                continue
            hook = str(info.get("command", ""))
            ms = info.get("durationMs")
            if is_number(ms) and ms >= 0:
                timed.setdefault(hook, []).append(float(ms))
            else:
                untimed[hook] = untimed.get(hook, 0) + 1
    hooks = []
    for hook, samples in timed.items():
        ordered = sorted(samples)
        n = len(ordered)
        hooks.append(
            {
                "hook": hook_label(hook),
                "samples": n,
                "p50_ms": round(percentile(ordered, 50)) if n >= P50_FLOOR else None,
                "p95_ms": round(percentile(ordered, 95)) if n >= P95_FLOOR else None,
                "max_ms": round(ordered[-1]),
            }
        )
    slowest_first(hooks)
    shown_untimed: dict[str, int] = {}
    for hook, n in untimed.items():
        if hook not in timed:
            label = hook_label(hook)
            shown_untimed[label] = shown_untimed.get(label, 0) + n
    return {"records": records, "hooks": hooks, "untimed": shown_untimed}


def cmd_stop_hook_timing(args: argparse.Namespace) -> int:
    return print_transcript_report(args.file, stop_hook_timing)


def cmd_run_start(args: argparse.Namespace) -> int:
    t = now()
    stamp = datetime.fromtimestamp(t, timezone.utc).strftime("%Y%m%dT%H%M%SZ")
    run = Path(args.data).resolve() / "runs" / stamp
    header = {
        "schema": 1,
        "session_id": args.session,
        "started_at": iso(t),
        "mode": args.mode,
        "session_evidence": args.session_evidence == "true",
        "findings": [],
    }
    if not write_json(run / "findings.json", header, exclusive=True):
        write_denied(run / "findings.json", "already exists")
    print(run.as_posix())
    return 0


def cmd_add(args: argparse.Namespace) -> int:
    path = Path(args.run) / "findings.json"
    doc = load(str(path))
    source = "stdin" if args.json is None else "--json"
    try:
        new = json.loads(sys.stdin.read() if args.json is None else args.json)
    except ValueError as exc:
        die(f"{source} is not JSON: {exc}")
    new = new if isinstance(new, list) else [new]
    have = {f.get("id") for f in doc["findings"]}
    day = run_date(doc)
    errors = []
    for f in new:
        if not isinstance(f, dict):
            errors.append("a finding is not an object")
            continue
        errors += finding_errors(f, day)
        if f.get("id") in have:
            errors.append(f"{f.get('id')}: duplicate id")
        have.add(f.get("id"))
    if errors:
        print("\n".join(errors))
        return 1
    doc["findings"] += new
    write_json(path, doc)
    print(f"added {len(new)}")
    return 0


def cmd_finish(args: argparse.Namespace) -> int:
    run = Path(args.run)
    doc = load(str(run / "findings.json"))
    errors = doc_errors(doc)
    if errors:
        print("\n".join(errors))
        return 1
    report = run / "report.md"
    text = publisher(args)(render(doc))
    with writing(report):
        report.write_text(text, encoding="utf-8", newline="\n")
    print(report.as_posix())
    return 0


GIT_ENV_OVERRIDES = (
    "GIT_DIR",
    "GIT_WORK_TREE",
    "GIT_INDEX_FILE",
    "GIT_COMMON_DIR",
    "GIT_OBJECT_DIRECTORY",
)


def resolve_repo_dir(raw: str | None) -> Path | None:
    if raw is None:
        return None
    path = Path(raw).resolve()
    if not path.is_dir():
        die(f"--repo-dir is not a directory: {raw}")
    return path


def git_env_for(repo_dir: Path | None) -> dict[str, str] | None:
    if repo_dir is None:
        return None
    return {k: v for k, v in os.environ.items() if k not in GIT_ENV_OVERRIDES}


def cmd_status_timing(args: argparse.Namespace) -> int:
    """Time `git status` with no index refresh, from git's own trace2 perf stream (R6)."""
    repo_dir = resolve_repo_dir(args.repo_dir)
    base_env = git_env_for(repo_dir)
    git_bin = shutil.which("git") or "git"
    probe = subprocess.run(  # noqa: S603  # fixed git rev-parse over repo_dir
        [git_bin, "rev-parse", "--show-toplevel"],
        cwd=repo_dir,
        env=base_env,
        capture_output=True,
        text=True,
    )
    if probe.returncode != 0:
        die("not inside a git repository")
    trace = Path(args.data).resolve() / "trace2-status.txt"
    with writing(trace):
        trace.parent.mkdir(parents=True, exist_ok=True)
        trace.unlink(missing_ok=True)
    env = {
        **(base_env if base_env is not None else os.environ),
        "GIT_TRACE2_PERF": str(trace),
        "GIT_TRACE2_PERF_BRIEF": "0",
    }
    for _ in range(args.runs):
        result = subprocess.run(  # noqa: S603  # fixed git status timing probe
            [git_bin, "--no-optional-locks", "status", "--porcelain"],
            cwd=repo_dir,
            env=env,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.PIPE,
            text=True,
        )
        if result.returncode != 0:
            die(f"git status failed ({result.returncode}): {result.stderr.strip()}")
    if not trace.is_file() or not trace.stat().st_size:
        die(f"git wrote no trace to {trace}")
    samples, version = [], ""
    for line in trace.read_text(encoding="utf-8", errors="replace").splitlines():
        cols = [c.strip() for c in line.split("|")]
        if len(cols) <= 5:
            continue
        if cols[3] == "version":
            version = cols[-1]
        if cols[3] == "atexit" and cols[1] == "d0":
            samples.append(round(float(cols[5]) * 1000, 3))
    ordered = sorted(samples)
    print(
        json.dumps(
            {
                "label": "status without index refresh",
                "command": "git --no-optional-locks status --porcelain",
                "git_version": version,
                "samples_ms": samples,
                "median_ms": median(samples),
                "min_ms": ordered[0] if ordered else None,
                "max_ms": ordered[-1] if ordered else None,
                "trace": trace.as_posix(),
            },
            indent=2,
        )
    )
    return 0


RUN_FIELDS = "databaseId,attempt,createdAt,startedAt,updatedAt,conclusion,workflowDatabaseId,workflowName"
JOBS_JQ = (
    "[.jobs[] | {name, conclusion, created_at, started_at, completed_at,"
    " steps: [(.steps // [])[] | {name, conclusion, started_at, completed_at}]}]"
)
PR_FIELDS = "number,createdAt,mergedAt,reviews,additions,deletions,changedFiles"


class GhError(Exception):
    pass


def gh_list(args: list[str], cwd: Path | None = None) -> tuple[list[dict], str]:
    """Run gh with the caller's environment; return the JSON array it printed and the line run."""
    line = shlex.join(["gh", *args])
    exe = shutil.which("gh")
    if exe is None:
        raise GhError(f"{line}: gh not found on PATH")
    try:
        result = subprocess.run(  # noqa: S603  # invokes resolved gh executable with caller args
            [exe, *args],
            cwd=cwd,
            env=git_env_for(cwd),
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="replace",
        )
    except OSError as exc:
        raise GhError(f"{line}: {exc}") from exc
    if result.returncode != 0:
        lines = [x.strip() for x in result.stderr.splitlines() if x.strip()]
        raise GhError(
            f"{line} failed ({result.returncode}): {lines[0] if lines else 'no error output'}"
        )
    try:
        doc = json.loads(result.stdout)
    except ValueError as exc:
        raise GhError(f"{line}: output is not JSON ({exc})") from exc
    if not isinstance(doc, list):
        raise GhError(f"{line}: output is not a JSON array")
    return [d for d in doc if isinstance(d, dict)], line


def whole(value: float) -> float:
    return int(value) if float(value).is_integer() else value


def median(samples: Sequence[float]) -> float | None:
    if not samples:
        return None
    ordered, mid = sorted(samples), len(samples) // 2
    return whole(
        ordered[mid] if len(ordered) % 2 else (ordered[mid - 1] + ordered[mid]) / 2
    )


def span_ms(start: object, end: object) -> int | None:
    a, b = parse_ts(start), parse_ts(end)
    return None if a is None or b is None else round((b - a) * 1000)


def stat(samples: Sequence[float], unit: str, command: str, excluded: int = 0) -> dict:
    return {
        "value": median(samples),
        "unit": unit,
        "samples": len(samples),
        "excluded": excluded,
        "command": command,
    }


SLOWEST_JOBS = 3


Declared = list[tuple[re.Pattern[str], int]]


def job_name_pattern(name: str) -> re.Pattern[str] | None:
    """The run-time job names a declared name can produce, or None when it has no literal text."""
    parts = re.split(r"\$\{\{.*?\}\}", name)
    if not "".join(parts).strip():
        return None
    if len(parts) == 1:
        return re.compile(re.escape(name) + r"( \(.+\))?")
    return re.compile(".+".join(re.escape(p) for p in parts))


def declared_timeouts(text: str) -> Declared:
    """(job name pattern, minutes) per job with a literal job-level timeout-minutes."""
    jobs: list[dict] = []
    in_jobs, job_indent, prop_indent = False, None, None
    for raw in text.splitlines():
        line = re.sub(r"\s+#.*$", "", raw).rstrip()
        stripped = line.lstrip()
        if not stripped or stripped.startswith("#"):
            continue
        indent = len(line) - len(stripped)
        if indent == 0:
            in_jobs = stripped == "jobs:"
            continue
        if not in_jobs:
            continue
        job_indent = indent if job_indent is None else job_indent
        if indent == job_indent:
            key = re.fullmatch(r"""["']?([\w-]+)["']?:""", stripped)
            jobs.append({"id": key.group(1) if key else None})
            prop_indent = None
            continue
        if not jobs or indent < job_indent:
            continue
        prop_indent = indent if prop_indent is None else prop_indent
        if indent == prop_indent:
            key, _, value = stripped.partition(":")
            jobs[-1][key.strip()] = value.strip().strip("\"'")
    found = []
    for job in jobs:
        minutes = job.get("timeout-minutes", "")
        pattern = job_name_pattern(job.get("name") or job.get("id") or "")
        if minutes.isdigit() and pattern:
            found.append((pattern, int(minutes)))
    return found


def workflow_timeouts(repo_dir: Path | None = None) -> dict[str, tuple[str, Declared]]:
    """Workflow name and path to (path, declared timeouts), from this checkout's workflow files."""
    git_bin = shutil.which("git") or "git"
    top = subprocess.run(  # noqa: S603  # fixed git rev-parse over repo_dir
        [git_bin, "rev-parse", "--show-toplevel"],
        cwd=repo_dir,
        env=git_env_for(repo_dir),
        capture_output=True,
        text=True,
    )
    if top.returncode != 0:
        return {}
    root = Path(top.stdout.strip())
    found: dict[str, tuple[str, Declared]] = {}
    for path in sorted((root / ".github" / "workflows").glob("*.y*ml")):
        try:
            text = path.read_text(encoding="utf-8")
        except (OSError, UnicodeDecodeError):
            continue
        rel = path.relative_to(root).as_posix()
        named = re.search(r"^name:\s*(.+?)\s*$", text, re.MULTILINE)
        entry = (rel, declared_timeouts(text))
        for key in (rel, named.group(1).strip("\"'") if named else None):
            if key:
                found.setdefault(key, entry)
    return found


def job_timeout(job: str, declared: Declared) -> int | None:
    """The timeout of the one declared job this name fits; None when none or several differ."""
    matches = {minutes for pattern, minutes in declared if pattern.fullmatch(job)}
    return matches.pop() if len(matches) == 1 else None


def run_minutes(runs: list[dict], command: str) -> dict:
    took = [span_ms(r.get("startedAt"), r.get("updatedAt")) for r in runs]
    total = sum(t for t in took if t is not None)
    return {
        "value": whole(round(total / 60000, 2)),
        "unit": "ci-minutes",
        "samples": sum(t is not None for t in took),
        "excluded": sum(t is None for t in took),
        "command": command,
    }


class CiTimingOptions(NamedTuple):
    runs: int
    job_runs: int
    top: int
    window_hours: float
    now: float


class WorkflowTimingContext(NamedTuple):
    job_runs: int
    list_line: str
    cost: dict
    file: tuple[str, Declared] | None


def ci_timing(
    repo: str,
    opts: CiTimingOptions,
    repo_dir: Path | None = None,
) -> dict:
    since = iso((opts.now - opts.window_hours * 3600) // 60 * 60)
    listed, list_line = gh_list(
        [
            "run",
            "list",
            "--repo",
            repo,
            "--created",
            f">={since}",
            "--limit",
            str(opts.runs),
            "--status",
            "completed",
            "--json",
            RUN_FIELDS,
        ]
    )
    groups: dict[str, tuple[str, list[dict]]] = {}
    for run in listed:
        wf_id, wf_name = run.get("workflowDatabaseId"), run.get("workflowName")
        if wf_id:
            key, label = f"id:{wf_id}", str(wf_name or f"(unnamed workflow {wf_id})")
        elif wf_name:
            key, label = f"name:{wf_name}", str(wf_name)
        else:
            key = f"run:{run.get('databaseId')}"
            label = f"(unnamed run {run.get('databaseId')})"
        groups.setdefault(key, (label, []))[1].append(run)
    costed = sorted(
        (
            (label, group, run_minutes(group, list_line))
            for label, group in groups.values()
        ),
        key=lambda g: (-g[2]["value"], -len(g[1]), g[0]),
    )
    files = workflow_timeouts(repo_dir) if costed[: opts.top] else {}
    workflows = [
        workflow_timing(
            repo,
            label,
            group,
            WorkflowTimingContext(
                job_runs=opts.job_runs,
                list_line=list_line,
                cost=cost,
                file=files.get(label),
            ),
        )
        for label, group, cost in costed[: opts.top]
    ]
    created = [t for r in listed if (t := parse_ts(r.get("createdAt"))) is not None]
    return {
        "repo": repo,
        "runs_listed": len(listed),
        "window": {
            "hours": whole(opts.window_hours),
            "since": since,
            "covered_from": iso(min(created)) if created else None,
            "truncated": len(listed) >= opts.runs,
        },
        "cost_ranking": [
            {
                "workflow": code_span(label),
                "runs_listed": len(group),
                "run_minutes": cost["value"],
            }
            for label, group, cost in costed
        ],
        "workflows": workflows,
        "commands": [list_line, *(line for w in workflows for line in w["commands"])],
    }


class _WorkflowJobStats:
    def __init__(self) -> None:
        self.waits: list[int] = []
        self.lengths: list[int] = []
        self.tests: list[int] = []
        self.by_step: dict[tuple[str, str], list[int]] = {}
        self.by_job: dict[str, list[int]] = {}
        self.no_wait = 0
        self.no_length = 0
        self.no_step = 0
        self.no_test = 0
        self.no_job = 0


def _run_length_ms(jobs: list[dict[str, Any]]) -> int | None:
    earliest: float | None = None
    latest: float | None = None
    for job in jobs:
        start = parse_ts(job.get("started_at"))
        end = parse_ts(job.get("completed_at"))
        if job.get("conclusion") != "skipped" and (start is None or end is None):
            return None
        if start is not None:
            earliest = start if earliest is None else min(earliest, start)
        if end is not None:
            latest = end if latest is None else max(latest, end)
    if earliest is None or latest is None:
        return None
    return round((latest - earliest) * 1000)


def _collect_job_steps(job: dict[str, Any], stats: _WorkflowJobStats) -> None:
    job_name = str(job.get("name"))
    for step in job.get("steps") or []:
        if step.get("conclusion") == "skipped":
            continue
        step_name = str(step.get("name"))
        is_test = "test" in step_name.lower()
        took = span_ms(step.get("started_at"), step.get("completed_at"))
        if took is None:
            stats.no_step += 1
            stats.no_test += is_test
            continue
        stats.by_step.setdefault((job_name, step_name), []).append(took)
        if is_test:
            stats.tests.append(took)


def _collect_run_jobs(jobs: list[dict[str, Any]], stats: _WorkflowJobStats) -> None:
    length_ms = _run_length_ms(jobs)
    if length_ms is None:
        stats.no_length += 1
    else:
        stats.lengths.append(length_ms)
    for job in jobs:
        if job.get("conclusion") == "skipped":
            continue
        wait = span_ms(job.get("created_at"), job.get("started_at"))
        if wait is None:
            stats.no_wait += 1
        else:
            stats.waits.append(wait)
        ran = span_ms(job.get("started_at"), job.get("completed_at"))
        if ran is None:
            stats.no_job += 1
        else:
            stats.by_job.setdefault(str(job.get("name")), []).append(ran)
        _collect_job_steps(job, stats)


def _slowest_workflow_jobs(
    by_job: dict[str, list[int]],
    jobs_cite: str,
    no_job: int,
    wf_file: tuple[str, Declared] | None,
) -> list[dict[str, Any]]:
    slowest_jobs: list[dict[str, Any]] = []
    for job_name, took in sorted(
        by_job.items(), key=lambda kv: (-(median(kv[1]) or 0), kv[0])
    )[:SLOWEST_JOBS]:
        minutes = job_timeout(job_name, wf_file[1]) if wf_file else None
        slowest_jobs.append(
            {
                "job": code_span(job_name),
                **stat(took, "elapsed-ms", jobs_cite, no_job),
                "max_ms": max(took),
                "timeout_minutes": minutes,
                "timeout_source": (
                    wf_file[0] if minutes is not None and wf_file else None
                ),
                "headroom_ms": None if minutes is None else minutes * 60000 - max(took),
            }
        )
    return slowest_jobs


def workflow_timing(
    repo: str,
    name: str,
    listed: list[dict],
    ctx: WorkflowTimingContext,
) -> dict:
    outcomes: dict[str, int] = {}
    for run in listed:
        outcome = inert(str(run.get("conclusion") or "unknown"))
        outcomes[outcome] = outcomes.get(outcome, 0) + 1
    succeeded = [r for r in listed if r.get("conclusion") == "success"]
    dated = [
        (t, r) for r in succeeded if (t := parse_ts(r.get("createdAt"))) is not None
    ]
    dated.sort(key=lambda tr: tr[0], reverse=True)
    newest = [r for _, r in dated[: ctx.job_runs]]
    stats = _WorkflowJobStats()
    job_lines: list[str] = []
    for run in newest:
        path = f"repos/{repo}/actions/runs/{run.get('databaseId')}/jobs"
        jobs, line = gh_list(["api", path, "--jq", JOBS_JQ])
        job_lines.append(line)
        _collect_run_jobs(jobs, stats)
    jobs_cite = "; ".join(job_lines)
    length = stat(stats.lengths, "ci-minutes", jobs_cite, stats.no_length)
    if length["value"] is not None:
        length["value"] = whole(round(length["value"] / 60000, 2))
    slowest = stat([], "elapsed-ms", jobs_cite, stats.no_step)
    if stats.by_step:
        (job_name, step_name), took = min(
            stats.by_step.items(), key=lambda kv: (-(median(kv[1]) or 0), kv[0])
        )
        slowest = {
            "job": code_span(job_name),
            "step": code_span(step_name),
            **stat(took, "elapsed-ms", jobs_cite, stats.no_step),
        }
    slowest_jobs = _slowest_workflow_jobs(
        stats.by_job, jobs_cite, stats.no_job, ctx.file
    )
    reruns = [
        r for r in listed if isinstance(r.get("attempt"), int) and r["attempt"] > 1
    ]
    return {
        "workflow": code_span(name),
        "runs_listed": len(listed),
        "run_minutes": ctx.cost,
        "outcomes": outcomes,
        "runs_timed": len(newest),
        "runs_excluded": len(succeeded) - len(dated),
        "queue_wait": stat(stats.waits, "wait-ms", jobs_cite, stats.no_wait),
        "run_length": length,
        "slowest_step": slowest,
        "slowest_jobs": slowest_jobs,
        "test_steps": stat(stats.tests, "elapsed-ms", jobs_cite, stats.no_test),
        "reruns": {
            "value": len(reruns),
            "unit": "count",
            "samples": len(listed),
            "command": ctx.list_line,
        },
        "commands": job_lines,
    }


def pr_timing(limit: int, repo_dir: Path | None = None) -> dict:
    prs, line = gh_list(
        ["pr", "list", "--state", "merged", "--limit", str(limit), "--json", PR_FIELDS],
        cwd=repo_dir,
    )
    first: list[int] = []
    merge: list[int] = []
    sizes: list[int] = []
    no_first = no_merge = no_size = 0
    for pr in prs:
        added, deleted = pr.get("additions"), pr.get("deletions")
        if isinstance(added, int) and isinstance(deleted, int):
            sizes.append(added + deleted)
        else:
            no_size += 1
        took = span_ms(pr.get("createdAt"), pr.get("mergedAt"))
        if took is None:
            no_merge += 1
        else:
            merge.append(took)
        created = parse_ts(pr.get("createdAt"))
        if created is None:
            no_first += 1
            continue
        stamps = [
            r.get("submittedAt")
            for r in pr.get("reviews") or []
            if isinstance(r, dict) and r.get("submittedAt") is not None
        ]
        parsed = [parse_ts(s) for s in stamps]
        if None in parsed:
            no_first += 1
            continue
        submitted = [s for s in parsed if s is not None and s >= created]
        if submitted:
            first.append(round((min(submitted) - created) * 1000))
    return {
        "prs": len(prs),
        "first_review": stat(first, "wait-ms", line, no_first),
        "open_to_merge": stat(merge, "wait-ms", line, no_merge),
        "size": stat(sizes, "count", line, no_size),
        "commands": [line],
    }


def print_gh_report(build: Callable[[], dict]) -> int:
    try:
        result = build()
    except GhError as exc:
        print(f"error: {exc}", file=sys.stderr)
        return 1
    print(json.dumps(result, indent=2))
    return 0


def cmd_ci_timing(args: argparse.Namespace) -> int:
    repo_dir = resolve_repo_dir(args.repo_dir)
    now = time.time() if args.now is None else parse_ts(args.now)
    if now is None:
        die(f"--now is not an ISO 8601 time: {args.now}")
    return print_gh_report(
        lambda: ci_timing(
            args.repo,
            CiTimingOptions(
                runs=args.runs,
                job_runs=args.job_runs,
                top=args.top,
                window_hours=args.window_hours,
                now=now,
            ),
            repo_dir=repo_dir,
        )
    )


def cmd_pr_timing(args: argparse.Namespace) -> int:
    repo_dir = resolve_repo_dir(args.repo_dir)
    return print_gh_report(lambda: pr_timing(args.limit, repo_dir=repo_dir))


def permission_counts(name: str, repo_dir: Path | None = None) -> dict:
    path = Path(name)
    if repo_dir is not None and not path.is_absolute():
        path = repo_dir / path
    if not path.exists():
        return {"file": name, "status": "missing"}
    try:
        text = path.read_text(encoding="utf-8")
    except (OSError, UnicodeDecodeError):
        return {"file": name, "status": "unreadable"}
    try:
        doc = json.loads(text)
    except ValueError:
        return {"file": name, "status": "invalid"}
    rules = doc.get("permissions", {}) if isinstance(doc, dict) else None
    if not isinstance(rules, dict):
        return {"file": name, "status": "invalid"}
    count = {
        k: len(v) if isinstance(v := rules.get(k), list) else 0 for k in ("ask", "deny")
    }
    return {"file": name, "status": "read", **count}


def cmd_permission_counts(args: argparse.Namespace) -> int:
    repo_dir = resolve_repo_dir(args.repo_dir)
    print(
        json.dumps(
            {"files": [permission_counts(f, repo_dir=repo_dir) for f in args.file]},
            indent=2,
        )
    )
    return 0


def main() -> int:
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(newline="\n", encoding="utf-8")  # type: ignore[union-attr]
    parser = argparse.ArgumentParser(description=(__doc__ or "").splitlines()[0])
    sub = parser.add_subparsers(dest="cmd", required=True)
    for name, fn in (
        ("validate", cmd_validate),
        ("rank", cmd_rank),
        ("render", cmd_render),
        ("transcript-counts", cmd_transcript_counts),
        ("stop-hook-timing", cmd_stop_hook_timing),
    ):
        p = sub.add_parser(name)
        p.add_argument("file")
        p.set_defaults(fn=fn)
    p = sub.add_parser("lock")
    p.add_argument("action", choices=("acquire", "heartbeat", "release", "status"))
    p.add_argument("--data", required=True)
    p.add_argument("--session", default="")
    p.add_argument("--invocation", default="")
    p.add_argument("--stale-minutes", type=float, default=60)
    p.set_defaults(fn=cmd_lock)
    p = sub.add_parser("adopt")
    p.add_argument("--data", required=True)
    p.add_argument("--session", required=True)
    p.add_argument("--findings", required=True)
    p.add_argument("--id", required=True)
    p.add_argument("--route-taken", required=True, choices=ROUTES)
    p.set_defaults(fn=cmd_adopt)
    p = sub.add_parser("adopted")
    p.add_argument("--data", required=True)
    p.add_argument("--session", required=True)
    p.set_defaults(fn=cmd_adopted)
    p = sub.add_parser("compare")
    p.add_argument("--data", required=True)
    p.add_argument("--findings", required=True)
    p.add_argument("--id", required=True)
    p.set_defaults(fn=cmd_compare)
    p = sub.add_parser("run-start")
    p.add_argument("--data", required=True)
    p.add_argument("--session", required=True)
    p.add_argument("--mode", required=True, choices=("attended", "unattended"))
    p.add_argument("--session-evidence", required=True, choices=("true", "false"))
    p.set_defaults(fn=cmd_run_start)
    p = sub.add_parser("add")
    p.add_argument("--run", required=True)
    p.add_argument("--json")
    p.set_defaults(fn=cmd_add)
    p = sub.add_parser("finish")
    p.add_argument("--run", required=True)
    p.set_defaults(fn=cmd_finish)
    for command in (p, sub.choices["render"]):
        command.add_argument(
            "--sources-file",
            default="",
            help="the transcript_sources_file option, whose identifiers the report redacts",
        )
        command.add_argument(
            "--redact-identifiers",
            default="",
            help="the redact_identifiers option: more names and paths the report redacts",
        )
    p = sub.add_parser("status-timing")
    p.add_argument("--data", required=True)
    p.add_argument("--runs", type=int, default=5)
    p.add_argument("--repo-dir", default=None)
    p.set_defaults(fn=cmd_status_timing)
    p = sub.add_parser("ci-timing")
    p.add_argument("--repo", required=True)
    p.add_argument("--repo-dir", default=None)
    p.add_argument("--window-hours", type=float, default=24)
    p.add_argument(
        "--now", help="the time the window ends, ISO 8601 (default: the clock)"
    )
    p.add_argument("--runs", type=int, default=1000)
    p.add_argument("--top", type=int, default=5)
    p.add_argument("--job-runs", type=int, default=10)
    p.set_defaults(fn=cmd_ci_timing)
    p = sub.add_parser("pr-timing")
    p.add_argument("--limit", type=int, default=20)
    p.add_argument("--repo-dir", default=None)
    p.set_defaults(fn=cmd_pr_timing)
    p = sub.add_parser("permission-counts")
    p.add_argument("--file", action="append", required=True)
    p.add_argument("--repo-dir", default=None)
    p.set_defaults(fn=cmd_permission_counts)
    p = sub.add_parser("lint-catalog")
    p.add_argument("--repo-dir", default=None)
    p.add_argument("paths", nargs="+")
    p.set_defaults(fn=cmd_lint_catalog)
    args = parser.parse_args()
    return args.fn(args)


if __name__ == "__main__":
    sys.exit(main())
