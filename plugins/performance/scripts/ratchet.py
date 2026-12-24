# GENERATED from lib/ratchet.py by scripts/sync-shared-copies.sh. Do not edit this copy:
# edit the canonical source, then rerun the script.
"""Counter ceilings a CI step can enforce: the ratchet behind /performance:protect.

A ceilings file names counters, each with the shell command that measures it,
the `<field>=<number>` token its stdout carries, the ceiling it may not rise
above, and the goal it protects. Only counters belong here. A duration swings
with host load, so a checked-in duration ceiling fails at random and teaches
people to raise it; a count does not move unless the code does.

A per-file counter keeps one ceiling per file instead of one for the repository,
so a fix in one file cannot pay for a new violation in another. Its command
prints one `<path> <field>=<number>` line per file with a count above 0; a file
it does not print counts 0, and a file with no ceiling has a ceiling of 0.

Subcommands:
    check            Run every counter. Exit 1 naming each counter, or each file
                     of a per-file counter, above its ceiling. With --base-ref
                     <ref>, also exit 1 when the ceilings file allows more than
                     it did at the merge base with <ref>, without a new reason.
    propose-tighten  Print the lower ceiling for every counter or file measured
                     below its own, measured like add. Writes only with --write,
                     and never raises one.
    add              Measure a new counter twice by default (--runs N sets the
                     count, at least 1) and record the agreed value as its
                     ceiling (--per-file: one ceiling per file). Runs that
                     disagree are refused: a ratchet on a counter that moves by
                     itself fails at random (reference/harness-integrity.md
                     rule 1).

Break glass: with "break_glass": true in the ceilings file, a per-file counter's
file may sit one above its ceiling for each inline exception in it of the shape
    ratchet-break-glass(<counter name>): reason=<why>; expires=<YYYY-MM-DD>; approved-by=<person>
An exception missing a field, or past its expiry, fails the check. Exceptions
are read in each file the command prints or the counter has a ceiling for. With
the key false or absent, exceptions are not read.

Reasons: --base-ref reports a raised or new ceiling, a changed command, field or
ceiling shape, a removed counter, and break_glass switched on. A renamed file
keeps its ceiling, and a new counter needs no reason. To allow the rest, write why
in "reasons" under the counter's name, or under "break_glass". A reason that the
merge base already has does not count again.

Commands run through the shell from the current directory, so run this from the
repository root. Nothing here knows which CI system calls it. A command still
running after TIMEOUT_SECONDS, or when the ratchet is interrupted, is stopped
together with every process it started.

File shape:
    {"break_glass": false,
     "reasons": {"<counter name>": "<why it allows more now>"},
     "counters": [{"name": "...", "command": "...", "field": "spawns",
                   "ceiling": 6, "goal": "..."},
                  {"name": "...", "command": "...", "field": "violations",
                   "ceilings": {"src/a.ts": 3}, "goal": "..."}]}

Exit: 0 every counter at or below its ceiling; 1 a counter or file above it, or
a malformed or expired break-glass exception, or a loosened ceilings file without
a new reason, or a goal that puts a rule at warn with no end date (a past date
passes); 2 the ratchet could not run (a malformed file, a missing field, a failed
command, a base ref that git cannot resolve), or add refused the counter.
"""

from __future__ import annotations

import argparse
import contextlib
import datetime
import json
import math
import os
import re
import signal
import subprocess
import sys
import time
from collections.abc import Callable
from pathlib import Path
from typing import Any, NoReturn, cast

if sys.platform == "win32":
    import ctypes
    from ctypes import wintypes

    CREATE_SUSPENDED = 0x4
    PROCESS_TERMINATE = 0x1
    PROCESS_SET_QUOTA = 0x100
    PROCESS_SUSPEND_RESUME = 0x800
    KERNEL32 = ctypes.WinDLL("kernel32", use_last_error=True)
    KERNEL32.OpenProcess.restype = wintypes.HANDLE
    KERNEL32.CreateJobObjectW.restype = wintypes.HANDLE
    KERNEL32.AssignProcessToJobObject.argtypes = [wintypes.HANDLE, wintypes.HANDLE]
    KERNEL32.TerminateJobObject.argtypes = [wintypes.HANDLE, wintypes.UINT]

DEFAULT_FILE = ".performance/ratchets.json"
KEYS = ("name", "command", "field", "ceiling", "goal")
PER_FILE_KEYS = ("name", "command", "field", "ceilings", "goal")
OPTIONAL_FILE_KEYS = {"break_glass", "reasons"}
TIMEOUT_SECONDS = 300
STOP_GRACE_SECONDS = 5
SIGNAL_CHECK_SECONDS = 0.5
STOP_SIGNALS = [
    getattr(signal, name)
    for name in ("SIGINT", "SIGTERM", "SIGHUP")
    if hasattr(signal, name)
]
NUMBER = r"(\d+(?:\.\d+)?)"
MARKER = re.compile(r"ratchet-break-glass\(([^)]*)\):(.*)")
EXCEPTION_FIELDS = ("reason", "expires", "approved-by")
WARN_END_DATE = re.compile(r"\bwarn until (\d{4}-\d{2}-\d{2}), then error\b", re.I)
WARN = (
    r"""["'`]?(?<![\w./-])warn(?:ing)?"""
    r"""(?![\w(/]|\.\w|-(?!only|level|severity))["'`]?"""
)
COUNTED = (
    r"(?:findings?|diagnostics?|issues?|problems?|alerts?|events?|spans?|traces?|calls?"
    r"|annotations?|messages?|records?|entries|logs?|lines?|statements?)"
)
NOT_A_RULE = (
    r"(?<![\w./-])(?:hooks?|checks?|scripts?|commands?|process(?:es)?|spawns?|sessions?"
    r"|(?:one|per|each|every|an?)\s+(?!(?:rule|violation)\b)\w+)"
)
WARN_IN_ANOTHER_SENSE = re.compile(
    rf"""
    \b(?:{COUNTED}|(?:no|fewer|of)\ (?:(?:new|more)\ )?rules?)
        (?:[\s=:]+(?:at|of|with|to|on|in|as|set|left|reported|the|level|severity))*
        [\s=:]+{WARN}
        (?!(?:[^.]|\.(?!\s|$))*\b(?:for\ now|until|later|pending|undecided|tbd|no\ (?:end\ )?date)\b)
    | {WARN}(?:[\s-](?:only|level|severity)|!["'`]?)?\s+(?:rules|{COUNTED})\b
    | (?:\b(?:not|never|no\ longer)|n't)\s+(?:(?:be|stay|set|kept|left|moved)\s+)?
        (?:(?:at|on|to)\s+)?{WARN}
    | \b(?:was|were|previously|formerly)\s+at\s+{WARN}
    | \bmode\s*[=:]?\s*{WARN}
    | {WARN}\s+(?:path|branch|case|verdict|decision|outcome|result|output)\b
    | {NOT_A_RULE}\s+(?:(?:that|which)\s+)?(?:(?:still|only|currently)\s+)?
        (?:(?:is|are|runs?|stays?|remains?)\s+)?(?:still\s+)?
        in\s+(?:the\s+)?{WARN}\s+mode\b
    | (?<!["'`])(?<!\b(?:in|at|on|to)\ )(?<!\bin\ the\ )(?<![:=]\ ){WARN}\s+mode\b
    | \b(?:hooks?|checks?|scripts?|that|which|(?:enough|decides?|chooses?)\ to
        |(?:blocks?|exits?|fails?|stops?)\ on)\s+{WARN}
    | (?<!\bat\ ){WARN}\s+(?:the|an?|about|that|them|users?|people|once|twice)\b
    | {WARN}\s+(?:and|or)\s+(?:above|higher|(?:info|error|debug)(?:[\s-](?:level|severity))?\s+{COUNTED})\b
    """,
    re.IGNORECASE | re.VERBOSE,
)
RULE_AT_WARN = re.compile(
    rf"""
    (?!["'`]?warning){WARN}
    | \brule\s+(?:(?:only|currently|still)\s+)?warns\b
    | \b(?:at|is|are|stays?|remains?|still|(?:set|kept|configured|left)\ as
        |(?:set|moved?|changed|switched|turned|lowered|downgraded|back|down)\ to)
        \s+(?:the\s+|an?\s+)?{WARN}
    | \b(?:severity|level)[\s=:]+(?:of\s+)?{WARN}
    | {WARN}[\s-](?:severity|level|only)\b
    | \b(?:in|at|on|to)\s+(?:the\s+)?{WARN}\s+mode\b
    """,
    re.IGNORECASE | re.VERBOSE,
)

Number = int | float
PerFileCounts = dict[str, Number]
CounterEntry = dict[str, Any]
RatchetData = dict[str, Any]
JudgeRow = tuple[str, Number, Number, int, list[str]]


def fail(message: str) -> NoReturn:
    print(f"HARNESS FAIL: {message}", file=sys.stderr)
    raise SystemExit(2)


def is_number(value: object) -> bool:
    return (
        isinstance(value, (int, float))
        and not isinstance(value, bool)
        and math.isfinite(value)
    )


def load(path: str) -> RatchetData:
    try:
        text = Path(path).read_text(encoding="utf-8")
    except OSError as error:
        fail(f"cannot read the ceilings file {path}: {error}")
    return parse(path, text)


def parse(where: str, text: str) -> RatchetData:
    try:
        data = json.loads(text)
    except json.JSONDecodeError as error:
        fail(f"{where} is not valid JSON: {error}")
    validate(where, data)
    return cast(RatchetData, data)


def _validate_counter(where: str, raw_counter: object) -> str:
    if not isinstance(raw_counter, dict) or set(
        cast(CounterEntry, raw_counter)
    ) not in (set(KEYS), set(PER_FILE_KEYS)):
        fail(
            f"{where} must carry exactly the keys {', '.join(KEYS)}, "
            f"or {', '.join(PER_FILE_KEYS)} for a per-file counter."
        )
    counter = cast(CounterEntry, raw_counter)
    for key in ("name", "command", "field", "goal"):
        if not isinstance(counter[key], str) or not counter[key].strip():
            fail(f"{where}: {key} must be a non-empty string.")
    if "ceilings" in counter:
        raw_ceilings = counter["ceilings"]
        if not isinstance(raw_ceilings, dict):
            fail(f"{where}: ceilings must be an object of file path to ceiling.")
        for file, ceiling in cast(dict[object, object], raw_ceilings).items():
            if (
                not isinstance(file, str)
                or not file.strip()
                or not is_number(ceiling)
                or cast(Number, ceiling) < 0
            ):
                fail(
                    f"{where}: ceilings[{file!r}] must be a finite number of at least 0."
                )
    elif not is_number(counter["ceiling"]):
        fail(f"{where}: ceiling must be a finite number, got {counter['ceiling']!r}.")
    return cast(str, counter["name"])


def has_warn_end_date(goal: str) -> bool:
    for match in WARN_END_DATE.finditer(goal):
        with contextlib.suppress(ValueError):
            datetime.date.fromisoformat(match.group(1))
            return True
    return False


def says_rule_at_warn(goal: str) -> bool:
    return bool(RULE_AT_WARN.search(WARN_IN_ANOTHER_SENSE.sub(" ", goal)))


def way_to_error_severity(path: str, counter: CounterEntry, recorded: bool) -> str:
    if not recorded:
        return (
            "with today's count per file as the baseline (add --per-file), and leave "
            "warn out of the goal"
        )
    if "ceilings" in counter:
        return f"and take warn out of the goal in {path}"
    return (
        f"remove this entry from {path}, record the counter again with add --per-file "
        'and a goal without warn, and say why in "reasons" under '
        f"{counter['name']!r} (--base-ref asks for it)"
    )


def warn_goal_problem(
    path: str, counter: CounterEntry, *, recorded: bool = False
) -> str | None:
    goal: str = counter["goal"]
    if has_warn_end_date(goal) or not says_rule_at_warn(goal):
        return None
    return (
        f"{path}, counter {counter['name']!r}: the goal {goal!r} says that the rule is "
        "at warn and gives no real end date, so nothing ever makes it an error. "
        "Either ask the user for the date and end the goal with 'warn until "
        "<YYYY-MM-DD>, then error', or run the rule at error severity now, "
        f"{way_to_error_severity(path, counter, recorded)}. If no rule is at warn and "
        "the goal means what the command counts, say so: 'no new findings at warning "
        "severity'. Inventing a date, or rewording the goal while the rule stays at "
        "warn, is not a fix."
    )


def validate(path: str, data: object) -> None:
    if not isinstance(data, dict) or set(
        cast(dict[object, object], data)
    ) - OPTIONAL_FILE_KEYS != {"counters"}:
        fail(
            f'{path} must be an object with the key "counters" and, optionally, '
            '"break_glass" and "reasons".'
        )
    mapping = cast(dict[object, object], data)
    if not isinstance(mapping.get("break_glass", False), bool):
        fail(f'{path}: "break_glass" must be true or false.')
    reasons = mapping.get("reasons", {})
    if not isinstance(reasons, dict) or not all(
        isinstance(reason, str) and reason.strip()
        for reason in cast(dict[object, object], reasons).values()
    ):
        fail(f'{path}: "reasons" must be an object of counter name to its reason.')
    counters = mapping["counters"]
    if not isinstance(counters, list):
        fail(f'{path}: "counters" must be a list.')
    seen: set[str] = set()
    for index, counter in enumerate(cast(list[object], counters)):
        where = f"{path} counters[{index}]"
        name = _validate_counter(where, counter)
        if name in seen:
            fail(f"{where}: duplicate counter name {name!r}.")
        seen.add(name)


def save(path: str, data: RatchetData) -> None:
    try:
        Path(path).parent.mkdir(parents=True, exist_ok=True)
        with Path(path).open("w", encoding="utf-8") as handle:
            json.dump(data, handle, indent=2, ensure_ascii=False)
            handle.write("\n")
    except OSError as error:
        fail(f"cannot write the ceilings file {path}: {error}")


def start(command: str) -> tuple[subprocess.Popen[str], int]:
    process = subprocess.Popen(  # noqa: S602  # outside-limit: the ceilings file states each counter command as a shell line
        command,
        shell=True,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        text=True,
        start_new_session=sys.platform != "win32",
        creationflags=CREATE_SUSPENDED if sys.platform == "win32" else 0,
    )
    if sys.platform != "win32":
        return process, process.pid
    access = PROCESS_TERMINATE | PROCESS_SET_QUOTA | PROCESS_SUSPEND_RESUME
    handle = KERNEL32.OpenProcess(access, False, process.pid)
    job = KERNEL32.CreateJobObjectW(None, None)
    if not KERNEL32.AssignProcessToJobObject(job, handle):
        process.kill()
        fail(
            "cannot put a counter's command in a Windows job object: "
            f"error {ctypes.get_last_error()}."
        )
    if ctypes.WinDLL("ntdll").NtResumeProcess(wintypes.HANDLE(handle)) != 0:
        process.kill()
        fail("cannot resume a counter's command after it joined its job object.")
    return process, job


def run_program(program: str, *args: str) -> subprocess.CompletedProcess[str]:
    return subprocess.run(  # noqa: S603  # false-positive: no shell, and only this file names the program, https://docs.astral.sh/ruff/rules/subprocess-without-shell-equals-true/
        [program, *args],
        capture_output=True,
        encoding="utf-8",
        check=False,
    )


def run_git(*args: str) -> subprocess.CompletedProcess[str]:
    try:
        return run_program("git", *args)
    except OSError as error:
        fail(f"cannot run git: {error}")


def git(*args: str) -> str:
    result = run_git(*args)
    if result.returncode != 0:
        fail(f"git {' '.join(args)} failed: {result.stderr.strip()}")
    return result.stdout


def merge_base(ref: str) -> str:
    result = run_git("merge-base", ref, "HEAD")
    if result.returncode == 1:
        fail(
            f"{ref} and HEAD have no common commit in this clone. Fetch the full "
            "history of both (git fetch --unshallow, or a full checkout in CI), or "
            "pass the ref that this branch started from."
        )
    if result.returncode != 0:
        fail(f"git cannot resolve --base-ref {ref}: {result.stderr.strip()}")
    return result.stdout.strip()


def signal_session(session: int, signum: int) -> bool:
    groups = {session}
    with contextlib.suppress(OSError):
        listing = run_program("ps", "-A", "-o", "pid=")
        for pid in map(int, listing.stdout.split()):
            with contextlib.suppress(OSError):
                if os.getsid(pid) == session:
                    groups.add(os.getpgid(pid))
    alive = False
    for group in groups:
        with contextlib.suppress(OSError):
            os.killpg(group, signum)
            alive = True
    return alive


def stop(process: subprocess.Popen[str], holder: int) -> None:
    if sys.platform == "win32":
        KERNEL32.TerminateJobObject(holder, 1)
        process.kill()
    else:
        deadline = time.monotonic() + STOP_GRACE_SECONDS
        signal_session(holder, signal.SIGTERM)
        while signal_session(holder, 0):
            if time.monotonic() >= deadline:
                signal_session(holder, signal.SIGKILL)
                break
            time.sleep(0.05)
            process.poll()
    process.wait()


def _communicate_step(process: subprocess.Popen[str]) -> tuple[str, str] | None:
    try:
        return process.communicate(timeout=SIGNAL_CHECK_SECONDS)
    except subprocess.TimeoutExpired:
        return None


def run(name: str, command: str) -> str:
    caught: list[int] = []
    handlers = {
        signum: signal.signal(signum, lambda signum, _frame: caught.append(signum))
        for signum in STOP_SIGNALS
        if signal.getsignal(signum) in (signal.SIG_DFL, signal.default_int_handler)
    }
    stdout = stderr = ""
    timed_out = False
    try:
        process, holder = start(command)
        deadline = time.monotonic() + TIMEOUT_SECONDS
        while process.returncode is None:
            result = _communicate_step(process)
            if result is not None:
                stdout, stderr = result
            else:
                timed_out = time.monotonic() >= deadline
                if timed_out or caught:
                    stop(process, holder)
    finally:
        for signum, handler in handlers.items():
            signal.signal(signum, handler)
    if timed_out:
        fail(f"counter {name!r}: the command ran past {TIMEOUT_SECONDS}s.")
    if caught:
        signal.raise_signal(caught[0])
    if process.returncode != 0:
        fail(
            f"counter {name!r}: the command exited {process.returncode}. "
            f"stdout: {stdout.strip()!r} stderr: {stderr.strip()!r}"
        )
    return stdout


def number(name: str, field: str, text: str) -> Number:
    value: Number = float(text) if "." in text else int(text)
    if not is_number(value):
        fail(f"counter {name!r}: {field}={text[:40]}... is not a finite number.")
    return value


def measure(counter: CounterEntry) -> Number | PerFileCounts:
    name: str = counter["name"]
    field: str = counter["field"]
    stdout = run(name, counter["command"])
    if "ceilings" in counter:
        return per_file_counts(name, field, stdout)
    pattern = rf"(?<![\w.-]){re.escape(field)}={NUMBER}(?![\w.])"
    match = re.search(pattern, stdout)
    if match is None:
        fail(
            f"counter {name!r}: no numeric {field}=<number> token in the command's "
            f"stdout: {stdout.strip()!r}"
        )
    return number(name, field, match.group(1))


def per_file_counts(name: str, field: str, stdout: str) -> PerFileCounts:
    line_pattern = re.compile(rf"(\S.*?)\s+{re.escape(field)}={NUMBER}")
    counts: PerFileCounts = {}
    for line in stdout.splitlines():
        if not line.strip():
            continue
        match = line_pattern.fullmatch(line.strip())
        if match is None:
            fail(
                f"counter {name!r}: the line {line.strip()!r} is not "
                f"'<path> {field}=<number>'."
            )
        path = match.group(1)
        if path in counts:
            fail(f"counter {name!r}: {path} is printed twice.")
        counts[path] = number(name, field, match.group(2))
    return counts


def exception_problem(text: str, today: datetime.date) -> str | None:
    fields: dict[str, str] = {}
    for part in text.strip().removesuffix("-->").removesuffix("*/").split(";"):
        key, _, value = part.partition("=")
        fields[key.strip()] = value.strip()
    missing = [key for key in EXCEPTION_FIELDS if not fields.get(key)]
    if missing:
        return f"missing {', '.join(missing)}"
    try:
        expires = datetime.date.fromisoformat(fields["expires"])
    except ValueError:
        return f"expires={fields['expires']!r} is not a YYYY-MM-DD date"
    if expires < today:
        return f"expired {expires.isoformat()}"
    return None


def exceptions(name: str, path: str) -> tuple[int, list[str]]:
    try:
        with Path(path).open(encoding="utf-8", errors="replace") as handle:
            lines = handle.read().splitlines()
    except OSError:
        return 0, []
    today = datetime.datetime.now(tz=datetime.timezone.utc).astimezone().date()
    valid = 0
    problems: list[str] = []
    for line_number, line in enumerate(lines, 1):
        match = MARKER.search(line)
        if match is None or match.group(1).strip() != name:
            continue
        problem = exception_problem(match.group(2), today)
        if problem:
            problems.append(f"{path}:{line_number}: {problem}")
        else:
            valid += 1
    return valid, problems


def judge_files(
    counter: CounterEntry, counts: PerFileCounts, break_glass: bool
) -> list[JudgeRow]:
    ceilings: PerFileCounts = counter["ceilings"]
    rows: list[JudgeRow] = []
    for path in sorted(set(counts) | set(ceilings)):
        allowed, problems = (
            exceptions(counter["name"], path) if break_glass else (0, [])
        )
        rows.append(
            (path, counts.get(path, 0), ceilings.get(path, 0), allowed, problems)
        )
    return rows


def print_fix(counter: CounterEntry) -> None:
    name: str = counter["name"]
    print(
        f"FIX    {name}: remove the new occurrences until each count named above is "
        f"back at its ceiling. This command prints the counts: {counter['command']}\n"
        "       Raising a ceiling, changing the command or excluding a file is not a fix."
    )


def check_per_file(
    counter: CounterEntry, counts: PerFileCounts, break_glass: bool
) -> int:
    name: str = counter["name"]
    field: str = counter["field"]
    above = below = broken = 0
    for path, value, ceiling, allowed, problems in judge_files(
        counter, counts, break_glass
    ):
        for problem in problems:
            broken += 1
            print(f"BROKEN {name}: break-glass exception at {problem}")
        if value > ceiling + allowed:
            above += 1
            print(
                f"ABOVE  {name}: {path} {field}={value} > ceiling {ceiling}, "
                f"{value - ceiling - allowed:g} too many (protects: {counter['goal']})"
            )
        elif value > ceiling:
            print(
                f"EXCEPT {name}: {path} {field}={value} > ceiling {ceiling}, "
                f"held by {allowed} break-glass exception(s)"
            )
        elif value < ceiling:
            below += 1
    total = sum(counts.values())
    if above:
        print_fix(counter)
    if not above and not broken:
        tail = f"; propose-tighten can lower {below}" if below else ""
        print(
            f"OK     {name}: every file at or below its ceiling ({field}={total} total){tail}"
        )
    return above + broken


def at_merge_base(path: str, base_ref: str) -> tuple[RatchetData | None, str]:
    base = merge_base(base_ref)
    top = Path(git("rev-parse", "--show-toplevel").strip()).resolve()
    try:
        tracked = Path(path).resolve().relative_to(top).as_posix()
    except ValueError:
        fail(f"{path} is outside the repository {top}, so --base-ref cannot read it.")
    if not git("ls-tree", "--full-tree", "--name-only", base, "--", tracked):
        return None, base
    return parse(f"{path} at {base[:12]}", git("show", f"{base}:{tracked}")), base


def renames_since(base: str) -> dict[str, str]:
    fields = git("diff", "--name-status", "--diff-filter=R", "-M", "-z", base).split(
        "\0"
    )
    return dict(zip(fields[2::3], fields[1::3], strict=False))


def shape(counter: CounterEntry) -> str:
    return "one ceiling per file" if "ceilings" in counter else "one ceiling"


def loosened_counter(
    old: CounterEntry, new: CounterEntry | None, renamed: dict[str, str]
) -> list[str]:
    if new is None:
        return ["the counter was removed or renamed"]
    changes = [
        f"{key} {old[key]!r} -> {new[key]!r}"
        for key in ("command", "field")
        if old[key] != new[key]
    ]
    if shape(old) != shape(new):
        return [*changes, f"{shape(old)} -> {shape(new)}"]
    if "ceiling" in new:
        before, after = {"": old["ceiling"]}, {"": new["ceiling"]}
    else:
        before, after = old["ceilings"], new["ceilings"]
    for file, ceiling in after.items():
        origin = file if file in before else renamed.get(file, file)
        kept = origin != file and origin in after
        was = 0 if kept else before.get(origin, 0)
        if ceiling > was:
            note = f" (renamed from {origin}: remove that entry)" if kept else ""
            changes.append(f"{file} ceiling {was} -> {ceiling}{note}".strip())
    return changes


def reason_for(name: str, data: RatchetData) -> str:
    return " ".join(data.get("reasons", {}).get(name, "").split())


def check_against_base(path: str, base_ref: str, data: RatchetData) -> int:
    before, base = at_merge_base(path, base_ref)
    if before is None:
        print(f"NOTE   {path} is new since {base_ref}, so no ceiling is compared")
        return 0
    renamed = renames_since(base)
    after = {counter["name"]: counter for counter in data["counters"]}
    loosened = {
        counter["name"]: loosened_counter(counter, after.get(counter["name"]), renamed)
        for counter in before["counters"]
    }
    if data.get("break_glass", False) and not before.get("break_glass", False):
        loosened["break_glass"] = ["switched on"]
    unexplained = 0
    for name, changes in loosened.items():
        reason = reason_for(name, data)
        explained = reason and reason != reason_for(name, before)
        for change in changes:
            print(f"LOOSER {name}: {change}")
        if changes and explained:
            print(f"REASON {name}: {reason}")
        elif changes:
            unexplained += 1
            print(
                f"FIX    {name}: in {path}, restore what the merge base with {base_ref} "
                "has, and remove the new occurrences from the code. Moving them to "
                "another file or renaming the counter is not a fix. Only when the "
                f'change is intended, say why in "reasons" under "{name}", in words '
                "that the merge base does not have there yet."
            )
    return unexplained


def cmd_check(args: argparse.Namespace) -> int:
    data = load(args.file)
    counters: list[CounterEntry] = data["counters"]
    if not counters:
        fail(f"{args.file} lists no counters; a check over nothing protects nothing.")
    break_glass: bool = data.get("break_glass", False)
    above = check_against_base(args.file, args.base_ref, data) if args.base_ref else 0
    for counter in counters:
        problem = warn_goal_problem(args.file, counter, recorded=True)
        if problem:
            above += 1
            print(f"UNDATED {problem}")
        value = measure(counter)
        if isinstance(value, dict):
            above += check_per_file(counter, value, break_glass)
            continue
        ceiling: Number = counter["ceiling"]
        if value > ceiling:
            above += 1
            print(
                f"ABOVE  {counter['name']}: {counter['field']}={value} > "
                f"ceiling {ceiling}, {value - ceiling:g} too many "
                f"(protects: {counter['goal']})"
            )
            print_fix(counter)
        elif value < ceiling:
            print(
                f"OK     {counter['name']}: {counter['field']}={value} < "
                f"ceiling {ceiling}; propose-tighten can lower it"
            )
        else:
            print(f"OK     {counter['name']}: {counter['field']}={value} = ceiling")
    return 1 if above else 0


def measure_runs(counter: CounterEntry, runs: int) -> Number | PerFileCounts:
    values = [measure(counter) for _ in range(runs)]
    if any(value != values[0] for value in values[1:]):
        fail(
            f"counter {counter['name']!r} measured {' then '.join(map(str, values))} "
            f"on an unchanged subject. A ratchet on a counter that moves by itself "
            f"fails at random; pin whatever varies (a cache, a clock, a temp path) first."
        )
    return values[0]


def given_ref(text: str) -> str:
    if not text.strip():
        raise argparse.ArgumentTypeError(
            "is empty, so nothing would be compared: pass the ref this change is "
            "merged into, or leave the option out"
        )
    return text


def positive_int(text: str) -> int:
    try:
        value = int(text)
    except ValueError:
        value = 0
    if value < 1:
        raise argparse.ArgumentTypeError(
            f"must be an integer of at least 1, got {text!r}"
        )
    return value


def tighten_per_file(
    counter: CounterEntry, counts: PerFileCounts, break_glass: bool
) -> tuple[int, int]:
    name: str = counter["name"]
    changed = above = 0
    lowered: PerFileCounts = {}
    for path, value, ceiling, allowed, problems in judge_files(
        counter, counts, break_glass
    ):
        for problem in problems:
            print(f"BROKEN {name}: break-glass exception at {problem}")
        over = value > ceiling + allowed
        if problems or over:
            above += 1
            if over:
                print(f"ABOVE  {name}: {path} {value} > ceiling {ceiling}")
        elif value < ceiling:
            changed += 1
            print(f"TIGHTEN {name}: {path} ceiling {ceiling} -> {value}")
            ceiling = value
        if ceiling > 0:
            lowered[path] = ceiling
    counter["ceilings"] = lowered
    return changed, above


def cmd_propose_tighten(args: argparse.Namespace) -> int:
    data = load(args.file)
    counters: list[CounterEntry] = data["counters"]
    if not counters:
        fail(f"{args.file} lists no counters; there is nothing to tighten.")
    break_glass: bool = data.get("break_glass", False)
    changed = 0
    above = 0
    for counter in counters:
        value = measure_runs(counter, args.runs)
        if isinstance(value, dict):
            file_changed, file_above = tighten_per_file(counter, value, break_glass)
            changed += file_changed
            above += file_above
        elif value > counter["ceiling"]:
            above += 1
            print(f"ABOVE  {counter['name']}: {value} > ceiling {counter['ceiling']}")
        elif value < counter["ceiling"]:
            changed += 1
            print(f"TIGHTEN {counter['name']}: ceiling {counter['ceiling']} -> {value}")
            counter["ceiling"] = value
    if above:
        print("nothing written: a counter is above its ceiling; run check.")
        return 1
    if not changed:
        print("no ceiling can tighten")
    elif args.write:
        save(args.file, data)
        print(f"wrote {changed} lower ceiling(s) to {args.file}")
    else:
        print("dry run; pass --write to record these ceilings")
    return 0


def cmd_add(args: argparse.Namespace) -> int:
    data: RatchetData = (
        load(args.file) if Path(args.file).exists() else {"counters": []}
    )
    if args.break_glass is not None:
        data.setdefault("break_glass", args.break_glass == "on")
    entry: CounterEntry = {
        key: getattr(args, key) for key in ("name", "command", "field", "goal")
    }
    entry["ceilings" if args.per_file else "ceiling"] = {} if args.per_file else 0
    validate(args.file, {**data, "counters": [*data["counters"], entry]})
    problem = warn_goal_problem(args.file, entry)
    if problem:
        fail(problem)
    value = measure_runs(entry, args.runs)
    if isinstance(value, dict):
        entry["ceilings"] = {path: count for path, count in value.items() if count > 0}
        shown: str | Number = (
            f"{len(entry['ceilings'])} file ceiling(s), {sum(value.values())} total"
        )
    else:
        entry["ceiling"] = shown = value
    data["counters"].append(entry)
    save(args.file, data)
    print(f"added {args.name}: ceiling {shown} ({args.field}), in {args.file}")
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description=(__doc__ or "").split("\n", 1)[0])
    sub = parser.add_subparsers(dest="action", required=True)
    handlers: dict[str, Callable[[argparse.Namespace], int]] = {
        "check": cmd_check,
        "propose-tighten": cmd_propose_tighten,
        "add": cmd_add,
    }
    for name, handler in handlers.items():
        child = sub.add_parser(name)
        child.set_defaults(handler=handler)
        child.add_argument("--file", default=DEFAULT_FILE)
        if name == "check":
            child.add_argument("--base-ref", type=given_ref)
        else:
            child.add_argument("--runs", type=positive_int, default=2)
        if name == "propose-tighten":
            child.add_argument("--write", action="store_true")
        if name == "add":
            for flag in ("--name", "--command", "--field", "--goal"):
                child.add_argument(flag, required=True)
            child.add_argument("--per-file", action="store_true")
            child.add_argument("--break-glass", choices=("on", "off"))
    args = parser.parse_args()
    handler = cast(Callable[[argparse.Namespace], int], args.handler)
    return handler(args)


if __name__ == "__main__":
    raise SystemExit(main())
