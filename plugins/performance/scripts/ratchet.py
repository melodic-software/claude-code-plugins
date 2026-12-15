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
                     of a per-file counter, above its ceiling.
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

Commands run through the shell from the current directory, so run this from the
repository root. Nothing here knows which CI system calls it. A command still
running after TIMEOUT_SECONDS, or when the ratchet is interrupted, is stopped
together with every process it started.

File shape:
    {"break_glass": false,
     "counters": [{"name": "...", "command": "...", "field": "spawns",
                   "ceiling": 6, "goal": "..."},
                  {"name": "...", "command": "...", "field": "violations",
                   "ceilings": {"src/a.ts": 3}, "goal": "..."}]}

Exit: 0 every counter at or below its ceiling; 1 a counter or file above it, or
a malformed or expired break-glass exception; 2 the ratchet could not run (a
malformed file, a missing field, a failed command).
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
from collections.abc import Callable, Generator
from pathlib import Path
from types import FrameType
from typing import Any, NoReturn, Union, cast

DEFAULT_FILE = ".performance/ratchets.json"
KEYS = ("name", "command", "field", "ceiling", "goal")
PER_FILE_KEYS = ("name", "command", "field", "ceilings", "goal")
TIMEOUT_SECONDS = 300
STOP_GRACE_SECONDS = 5
HELD_SIGNALS = [
    getattr(signal, name)
    for name in ("SIGINT", "SIGTERM", "SIGHUP")
    if hasattr(signal, name)
]
NUMBER = r"(\d+(?:\.\d+)?)"
MARKER = re.compile(r"ratchet-break-glass\(([^)]*)\):(.*)")
EXCEPTION_FIELDS = ("reason", "expires", "approved-by")

Number = Union[int, float]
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
        with open(path, encoding="utf-8") as handle:
            data = json.load(handle)
    except OSError as error:
        fail(f"cannot read the ceilings file {path}: {error}")
    except json.JSONDecodeError as error:
        fail(f"{path} is not valid JSON: {error}")
    validate(path, data)
    return cast(RatchetData, data)


def _validate_counter(where: str, raw_counter: object) -> str:
    if not isinstance(raw_counter, dict):
        fail(
            f"{where} must carry exactly the keys {', '.join(KEYS)}, "
            f"or {', '.join(PER_FILE_KEYS)} for a per-file counter."
        )
    counter = cast(CounterEntry, raw_counter)
    if set(counter) not in (set(KEYS), set(PER_FILE_KEYS)):
        fail(
            f"{where} must carry exactly the keys {', '.join(KEYS)}, "
            f"or {', '.join(PER_FILE_KEYS)} for a per-file counter."
        )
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


def validate(path: str, data: object) -> None:
    if not isinstance(data, dict):
        fail(
            f'{path} must be an object with the key "counters" and, optionally, "break_glass".'
        )
    mapping = cast(dict[object, object], data)
    if set(mapping) - {"break_glass"} != {"counters"}:
        fail(
            f'{path} must be an object with the key "counters" and, optionally, "break_glass".'
        )
    if not isinstance(mapping.get("break_glass", False), bool):
        fail(f'{path}: "break_glass" must be true or false.')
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
        with open(path, "w", encoding="utf-8") as handle:
            json.dump(data, handle, indent=2, ensure_ascii=False)
            handle.write("\n")
    except OSError as error:
        fail(f"cannot write the ceilings file {path}: {error}")


def exit_on_signal(signum: int, _frame: FrameType | None) -> NoReturn:
    """Exit with 128 + signum, ignoring Ctrl-C and the stop signals from here on."""
    for held in HELD_SIGNALS:
        signal.signal(held, signal.SIG_IGN)
    raise SystemExit(128 + signum)


def run(name: str, command: str) -> str:
    process: subprocess.Popen[str] | None = None
    try:
        try:
            with signals_deferred():
                process = subprocess.Popen(
                    command,
                    shell=True,
                    stdout=subprocess.PIPE,
                    stderr=subprocess.PIPE,
                    text=True,
                    start_new_session=os.name != "nt",
                )
            stdout, stderr = process.communicate(timeout=TIMEOUT_SECONDS)
            exit_code = process.returncode
        except subprocess.TimeoutExpired:
            fail(f"counter {name!r}: the command ran past {TIMEOUT_SECONDS}s.")
        finally:
            stop(process)
    finally:
        stop(process)
    if exit_code != 0:
        fail(
            f"counter {name!r}: the command exited {exit_code}. "
            f"stdout: {stdout.strip()!r} stderr: {stderr.strip()!r}"
        )
    return stdout


@contextlib.contextmanager
def signals_deferred() -> Generator[None]:
    """Hold Ctrl-C and the stop signals while a counter starts, then act on the first.

    run() can stop a counter only once it holds the process, so a signal that
    lands while the counter starts waits until then.
    """
    caught: list[int] = []
    previous = {
        signum: signal.signal(signum, lambda signum, _frame: caught.append(signum))
        for signum in HELD_SIGNALS
        if signal.getsignal(signum) is exit_on_signal
    }
    try:
        yield
    finally:
        for signum, handler in previous.items():
            signal.signal(signum, handler)
        if caught:
            exit_on_signal(caught[0], None)


@contextlib.contextmanager
def signals_held() -> Generator[None]:
    """Ignore Ctrl-C and the stop signals, so none can cut a stop short."""
    previous = {
        signum: signal.signal(signum, signal.SIG_IGN) for signum in HELD_SIGNALS
    }
    try:
        yield
    finally:
        for signum, handler in previous.items():
            if handler is not None:
                signal.signal(signum, handler)


def stop(process: subprocess.Popen[str] | None) -> None:
    """Stop the counter's shell and every process it started.

    On POSIX they share the process group of the session the shell leads: send
    the group SIGTERM, then SIGKILL whatever is left after STOP_GRACE_SECONDS.
    On Windows, taskkill /T ends the shell's process tree. Ctrl-C and the stop
    signals are ignored until the shell is reaped. A counter that never started,
    or whose shell is reaped, needs no stop.

    run() calls it twice. A first signal can land before the first call starts,
    and exit_on_signal then ignores every later one, so the second call runs to
    the end.
    """
    if process is None or process.returncode is not None:
        return
    with signals_held():
        if os.name == "nt":
            with contextlib.suppress(OSError):
                subprocess.run(  # noqa: S603 - fixed argv
                    ["taskkill", "/T", "/F", "/PID", str(process.pid)],  # noqa: S607 - ships with Windows
                    capture_output=True,
                    check=False,
                )
            process.kill()
        else:
            deadline = time.monotonic() + STOP_GRACE_SECONDS
            with contextlib.suppress(OSError):
                os.killpg(process.pid, signal.SIGTERM)
                while time.monotonic() < deadline:
                    process.poll()
                    os.killpg(process.pid, 0)
                    time.sleep(0.05)
                os.killpg(process.pid, signal.SIGKILL)
        process.wait()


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
    """Count the valid break-glass exceptions for counter `name` in `path`."""
    try:
        with open(path, encoding="utf-8", errors="replace") as handle:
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
    """One (path, value, ceiling, allowed, problems) row per counted or ceilinged file."""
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


def check_per_file(
    counter: CounterEntry, counts: PerFileCounts, break_glass: bool
) -> int:
    name: str = counter["name"]
    field: str = counter["field"]
    above = below = 0
    for path, value, ceiling, allowed, problems in judge_files(
        counter, counts, break_glass
    ):
        for problem in problems:
            above += 1
            print(f"BROKEN {name}: break-glass exception at {problem}")
        if value > ceiling + allowed:
            above += 1
            print(
                f"ABOVE  {name}: {path} {field}={value} > ceiling {ceiling} "
                f"(protects: {counter['goal']})"
            )
        elif value > ceiling:
            print(
                f"EXCEPT {name}: {path} {field}={value} > ceiling {ceiling}, "
                f"held by {allowed} break-glass exception(s)"
            )
        elif value < ceiling:
            below += 1
    total = sum(counts.values())
    if not above:
        tail = f"; propose-tighten can lower {below}" if below else ""
        print(
            f"OK     {name}: every file at or below its ceiling ({field}={total} total){tail}"
        )
    return above


def cmd_check(args: argparse.Namespace) -> int:
    data = load(args.file)
    counters: list[CounterEntry] = data["counters"]
    if not counters:
        fail(f"{args.file} lists no counters; a check over nothing protects nothing.")
    break_glass: bool = data.get("break_glass", False)
    above = 0
    for counter in counters:
        value = measure(counter)
        if isinstance(value, dict):
            above += check_per_file(counter, value, break_glass)
            continue
        ceiling: Number = counter["ceiling"]
        if value > ceiling:
            above += 1
            print(
                f"ABOVE  {counter['name']}: {counter['field']}={value} > "
                f"ceiling {ceiling} (protects: {counter['goal']})"
            )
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
    for held in HELD_SIGNALS:
        if signal.getsignal(held) in (signal.SIG_DFL, signal.default_int_handler):
            signal.signal(held, exit_on_signal)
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
        if name != "check":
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
