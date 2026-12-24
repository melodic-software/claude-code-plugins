# GENERATED from lib/transcript_run.py by scripts/sync-shared-copies.sh. Do not edit this copy:
# edit the canonical source, then rerun the script.
from __future__ import annotations

import json
import math
import os
import re
import shlex
import shutil
import signal
import socket
import subprocess
import sys
import threading
import time
from collections.abc import Callable, Iterable, Sequence
from dataclasses import asdict, dataclass, field, replace
from pathlib import Path
from typing import Any, TypeGuard, cast

import redact
import session_record
import transcript_reader
from transcript_ingest import (
    DRIFT_KEYS,
    RULES_ENTRY,
    STATE_KEY_ENTRY,
    V1_TALLY,
    IngestState,
    _emit,
    _is_days,
    _safe_segment,
    _safe_session_id,
)
from transcript_ingest import SEGMENT as SEGMENT
from transcript_ingest import SESSION_ID as SESSION_ID
from transcript_ingest import V1_BLOCKERS as V1_BLOCKERS
from transcript_ingest import V1_PENDING as V1_PENDING
from transcript_ingest import Window as Window
from transcript_ingest import floored_cutoff as _floored_cutoff
from transcript_ingest import ingest as _ingest
from transcript_ingest import v1_entries as v1_entries
from transcript_limits import (
    LOCK_NAME,
    HostLock,
    _Meter,
    apply_limits,
    data_dir_lock,
    local_lock,
    peak_rss_bytes,
)
from transcript_limits import CeilingReached as CeilingReached
from transcript_limits import DeadlineReached as DeadlineReached
from transcript_sources import (
    DEFAULT_CLEANUP_DAYS,
    DIAGNOSTICS_DIR,
    DIAGNOSTICS_SCHEMA,
    Gap,
    HostLimits,
    SourceEntry,
    Sources,
    iso,
    local_platform,
    read_diagnostics,
    write_diagnostics,
)

PROTOCOL = 1
# The abstract socket name `\0<name>.<uid>` must fit sun_path: https://man7.org/linux/man-pages/man7/unix.7.html
LOCK_NAME_RE = re.compile(r"[A-Za-z0-9][A-Za-z0-9._-]{0,79}")
MODULES = (
    "claude_config_dir",
    "claude_projects",
    "transcript_reader",
    "transcript_values",
    "redact",
    "friction_scan",
    "session_record",
    "transcript_sources",
    "transcript_limits",
    "transcript_ingest",
    "transcript_run",
)
MESSAGE_KINDS = frozenset(
    {
        "hello",
        "record",
        "carried_over",
        "v1",
        "history_prompt",
        "listing",
        "diag",
        "gap",
    }
)
DATA_KINDS = frozenset(
    {"hello", "record", "carried_over", "v1", "history_prompt", "listing"}
)
SESSION_KINDS = frozenset({"record", "carried_over"})
HISTORY_KEY = re.compile(r"[0-9a-f]{16}")
GAP_KINDS = frozenset(
    {
        "unreachable",
        "busy",
        "partial",
        "backstop_kill",
        "lock_timeout",
        "protocol",
        "unreadable",
        "sandboxed",
    }
)
MAX_FINGERPRINT_LINE = 64 * 1024
MAX_MESSAGE_BYTES = 32 * 1024 * 1024
CC_VERSION_TIMEOUT_S = 10
# ssh's own errors exit 255 (https://man.openbsd.org/ssh#EXIT_STATUS); a shell's command not found, 127
# (https://pubs.opengroup.org/onlinepubs/9799919799/utilities/V3_chap02.html#tag_19_08_02).
UNREACHABLE_EXITS = frozenset({255, 127})
# A shell's exit for a command SIGKILL or SIGSEGV ended: https://pubs.opengroup.org/onlinepubs/9799919799/utilities/V3_chap02.html#tag_19_08_02
SHELL_SIGNAL_EXITS = frozenset({128 + 9, 128 + 11})
BACKSTOP_EXIT = 75
HARD_DEADLINE_GRACE_S = 60
RUN_KINDS = frozenset({"ingest", "lookup"})
RETRY_SOURCE_FLAG = "--source"
COUNT_KEYS = (
    "scanned",
    "ingested",
    "skipped_unchanged",
    "skipped_expired",
    "skipped_orphaned",
    "history_prompts",
    "files",
    "bytes",
    "drift",
)
LOCK_POLL_S = 0.25
DATA_LOCK_FILE = "transcript-run.lock"

LOADER = (
    "import json,sys,types\n"
    "r=sys.stdin.buffer\n"
    "h=json.loads(r.read(int(r.readline())))\n"
    "d={}\n"
    'for n,k,s in h["entries"]:\n'
    " b=r.read(s)\n"
    ' if k=="module":\n'
    '  m=types.ModuleType(n);m.__file__="/shipped/lib/"+n+".py";sys.modules[n]=m\n'
    '  exec(compile(b,m.__file__,"exec"),m.__dict__)\n'
    " else:d[n]=b\n"
    'sys.modules["transcript_run"].remote_main(h,d,r)\n'
)


@dataclass(frozen=True)
class RunResult:
    gaps: tuple[Gap, ...]
    diagnostics_path: Path | None
    sources_done: tuple[str, ...]

    @property
    def exit_code(self) -> int:
        return 1 if self.gaps else 0


@dataclass
class RemoteRead:
    hello: dict | None = None
    records: list[dict] = field(default_factory=list)
    gone: list[tuple[str, str]] = field(default_factory=list)
    diags: list[dict] = field(default_factory=list)
    gaps: list[Gap] = field(default_factory=list)
    end: dict | None = None
    v1: dict | None = None
    returncode: int | None = None


def command(via: Iterable[str] | None) -> list[str]:
    if via:
        return [*via, shlex.join(["python3", "-I", "-c", LOADER])]
    return [sys.executable or "python3", "-I", "-c", LOADER]


def _data_entries() -> list[tuple[str, Path]]:
    return [
        (RULES_ENTRY, redact.RULES_FILE),
        (STATE_KEY_ENTRY, session_record.STATE_KEY),
    ]


def _read_bytes_or_none(path: Path) -> bytes | None:
    try:
        return path.read_bytes()
    except OSError:
        return None


def manifest(args: dict) -> bytes:
    here = Path(__file__).resolve().parent
    entries: list[tuple[str, str, bytes]] = [
        (name, "module", (here / f"{name}.py").read_bytes()) for name in MODULES
    ]
    for name, path in _data_entries():
        data = _read_bytes_or_none(path)
        if data is not None:
            entries.append((name, "data", data))
    header = json.dumps(
        {
            "protocol": PROTOCOL,
            "entries": [[n, k, len(b)] for n, k, b in entries],
            "args": args,
        }
    ).encode("utf-8")
    return b"".join(
        [str(len(header)).encode("ascii"), b"\n", header, *(b for _, _, b in entries)]
    )


@dataclass(frozen=True)
class RemoteReadConfig:
    fingerprints: Iterable[dict] = ()
    options: dict | None = None
    data_dir: str | None = None
    timeout_s: float | None = None
    on_message: Callable[[dict], None] | None = None


def read_remote(
    entry: SourceEntry,
    *,
    config: RemoteReadConfig | None = None,
    **kwargs: Any,
) -> RemoteRead:
    if config is not None:
        if kwargs:
            raise TypeError("pass either config or keyword arguments, not both")
        cfg = config
    else:
        cfg = RemoteReadConfig(**kwargs)
    fingerprints = cfg.fingerprints
    options = cfg.options
    data_dir = cfg.data_dir
    timeout_s = cfg.timeout_s
    on_message = cfg.on_message
    args = {"config_dir": entry.config_dir, **(options or {})}
    args.pop("data_lock", None)
    if not entry.via and not args.get("capped"):
        if data_dir is None:
            raise ValueError("a local read needs the caller's data dir for its lock")
        args["data_lock"] = str(Path(data_dir) / DATA_LOCK_FILE)
    payload = manifest(args)
    payload += b"".join(json.dumps(fp).encode("utf-8") + b"\n" for fp in fingerprints)
    result = RemoteRead()
    try:
        child = subprocess.Popen(  # noqa: S603  # false-positive: argument list, no shell; runs configured local or remote transcript reader command
            command(entry.via),
            stdin=subprocess.PIPE,
            stdout=subprocess.PIPE,
            stderr=subprocess.DEVNULL,
            cwd=Path(os.sep).resolve(),
            start_new_session=os.name == "posix",
        )
    except OSError as exc:
        result.gaps.append(
            Gap(
                entry.name,
                "unreachable",
                f"the reader could not start ({type(exc).__name__})",
            )
        )
        return result
    deadline = None if timeout_s is None else time.monotonic() + timeout_s
    feeder = threading.Thread(target=_feed, args=(child.stdin, payload), daemon=True)
    feeder.start()
    outcome: dict[str, object] = {}
    reader = threading.Thread(
        target=_read_stream,
        args=(entry, child.stdout, result, on_message, outcome),
        daemon=True,
    )
    reader.start()
    expired = False
    try:
        reader.join(_remaining(deadline))
        if reader.is_alive():
            expired = True
            _kill(child)
            reader.join()
        elif "fault" in outcome or "error" in outcome:
            _kill(child)
        try:
            result.returncode = child.wait(timeout=_remaining(deadline))
        except subprocess.TimeoutExpired:
            expired = True
            _kill(child)
    except BaseException:
        _kill(child)
        raise
    finally:
        result.returncode = child.wait()
        feeder.join()
    if "error" in outcome:
        raise cast(BaseException, outcome["error"])
    fault = cast("str | None", outcome.get("fault"))
    closing = _closing_gap(entry, result, fault, timeout_s if expired else None)
    if closing is not None:
        result.gaps.append(closing)
    return result


def _remaining(deadline: float | None) -> float | None:
    return None if deadline is None else max(0.0, deadline - time.monotonic())


def _read_stream(
    entry: SourceEntry, stdout, result: RemoteRead, on_message, outcome: dict
) -> None:
    try:
        fault = _parse(entry, stdout, result, on_message)
    except BaseException as exc:
        outcome["error"] = exc
        return
    if fault is not None:
        outcome["fault"] = fault


def _kill(child: subprocess.Popen) -> None:
    if os.name == "posix":
        try:
            os.killpg(child.pid, signal.SIGKILL)
            return
        except OSError:
            pass
    child.kill()


def _closing_gap(
    entry: SourceEntry,
    result: RemoteRead,
    fault: str | None,
    expired_after: float | None,
) -> Gap | None:
    code = result.returncode
    if expired_after is not None and result.end is None:
        kind = "partial" if result.hello is not None else "unreachable"
        return Gap(
            entry.name,
            kind,
            f"the read passed its {expired_after:g} s wall-time limit and was killed",
        )
    if (
        fault is None
        and result.end is None
        and code is not None
        and (code < 0 or code == BACKSTOP_EXIT or code in SHELL_SIGNAL_EXITS)
    ):
        return Gap(
            entry.name,
            "backstop_kill",
            f"the reader was ended by its memory backstop or a signal (exit {code})",
        )
    if result.hello is None:
        kind = (
            "unreachable" if fault is None and code in UNREACHABLE_EXITS else "protocol"
        )
        return Gap(
            entry.name, kind, fault or f"the reader exited {code} before its hello"
        )
    if fault is not None:
        return Gap(entry.name, "protocol", fault)
    if result.end is None:
        return Gap(
            entry.name,
            "protocol",
            f"the stream ended without its end line (exit {code})",
        )
    return None


def _feed(stdin, payload: bytes) -> None:
    try:
        stdin.write(payload)
        stdin.close()
    except (BrokenPipeError, OSError):
        pass


def _parse_session_msg(
    kind: str,
    message: dict[str, Any],
    result: RemoteRead,
    on_message: Callable[[dict], None] | None,
) -> str | None:
    if not (
        _safe_session_id(message.get("session_id"))
        and _safe_segment(message.get("project"))
    ):
        return f"a {kind} whose session_id is not a plain name or whose project is not a segment"
    if not isinstance(message.get("record"), dict):
        return f"a {kind} message without its record"
    if kind == "record" and on_message is None:
        result.records.append(message)
    return None


def _parse_listing_msg(message: dict[str, Any], result: RemoteRead) -> str | None:
    gone, unlisted = message.get("gone"), message.get("unlisted")
    if not isinstance(gone, list) or not all(
        isinstance(s, list)
        and len(s) == 2
        and _safe_segment(s[0])
        and _safe_session_id(s[1])
        for s in gone
    ):
        return "a listing whose gone sessions are not (segment, session_id) pairs"
    if not isinstance(unlisted, list) or not all(_safe_segment(s) for s in unlisted):
        return "a listing whose unlisted projects are not segments"
    result.gone.extend(tuple(s) for s in gone)
    return None


def _parse_v1_msg(message: dict[str, Any], result: RemoteRead) -> str | None:
    keys, entries = message.get("rebuild_keys"), message.get("entries")
    if (
        not all(_is_count(message.get(name)) for name in V1_TALLY)
        or not isinstance(keys, list)
        or not all(
            isinstance(k, list)
            and len(k) == 2
            and _safe_segment(k[0])
            and _safe_session_id(k[1])
            for k in keys
        )
    ):
        return "a v1 tally whose counts are not counts or whose rebuild keys are not (segment, session_id) pairs"
    if not isinstance(entries, list) or not all(
        isinstance(e, list) and len(e) == 2 and all(isinstance(part, str) for part in e)
        for e in entries
    ):
        return "a v1 tally whose entries are not (path, type) pairs"
    result.v1 = message
    return None


def _dispatch_message(
    entry: SourceEntry,
    kind: str,
    message: dict[str, Any],
    result: RemoteRead,
    on_message: Callable[[dict], None] | None,
) -> str | None:
    if result.hello is None:
        if kind != "hello" or message.get("protocol") != PROTOCOL:
            return f"expected hello for protocol {PROTOCOL}, got {kind} protocol {message.get('protocol')!r}"
        result.hello = message
        return None
    if kind in SESSION_KINDS:
        return _parse_session_msg(kind, message, result, on_message)
    if kind == "history_prompt":
        prompt = message.get("prompt")
        if not (
            isinstance(prompt, dict)
            and isinstance(prompt.get("key"), str)
            and HISTORY_KEY.fullmatch(prompt["key"])
        ):
            return "a history prompt without a plain key"
        return None
    if kind == "listing":
        return _parse_listing_msg(message, result)
    if kind == "v1":
        return _parse_v1_msg(message, result)
    if kind == "gap":
        gap_kind = message.get("gap")
        pid = message.get("holder_pid")
        result.gaps.append(
            Gap(
                entry.name,
                gap_kind if gap_kind in GAP_KINDS else "protocol",
                str(message.get("detail", "")),
                holder_pid=pid
                if isinstance(pid, int) and not isinstance(pid, bool)
                else None,
            )
        )
        return None
    if kind == "diag":
        result.diags.append(message)
        if message.get("event") == "end":
            result.end = message
    return None


def _parse(
    entry: SourceEntry,
    stdout: Any,
    result: RemoteRead,
    on_message: Callable[[dict], None] | None,
) -> str | None:
    while frame := stdout.readline(MAX_MESSAGE_BYTES + 1):
        if len(frame) > MAX_MESSAGE_BYTES:
            return f"a line over {MAX_MESSAGE_BYTES} bytes"
        if not frame.endswith(b"\n"):
            return "truncated line"
        try:
            message = json.loads(frame)
        except ValueError:
            return "a line that is not JSON"
        kind = message.get("kind") if isinstance(message, dict) else None
        if not isinstance(kind, str) or kind not in MESSAGE_KINDS:
            return f"unknown message kind {kind!r}"
        fault = _dispatch_message(entry, kind, message, result, on_message)
        if fault is not None:
            return fault
        if kind in DATA_KINDS and on_message is not None:
            on_message(message)
    return None


def cc_version() -> str | None:
    exe = shutil.which("claude")
    if exe is None:
        return None
    try:
        done = subprocess.run(  # noqa: S603  # false-positive: argument list, no shell; resolved claude binary queried for --version
            [exe, "--version"],
            stdin=subprocess.DEVNULL,
            capture_output=True,
            text=True,
            timeout=CC_VERSION_TIMEOUT_S,
        )
    except (OSError, subprocess.SubprocessError):
        return None
    words = done.stdout.split()
    return words[0] if done.returncode == 0 and words else None


def cleanup_period_days(config_dir: Path) -> int | None:
    try:
        settings = json.loads(
            (config_dir / "settings.json").read_text(encoding="utf-8")
        )
    except FileNotFoundError:
        return DEFAULT_CLEANUP_DAYS
    except (OSError, ValueError):
        return None
    if not isinstance(settings, dict) or "cleanupPeriodDays" not in settings:
        return DEFAULT_CLEANUP_DAYS
    days = settings["cleanupPeriodDays"]
    return (
        days
        if isinstance(days, int) and not isinstance(days, bool) and days >= 1
        else None
    )


def _known(stream) -> tuple[dict[tuple[str, str], tuple[dict, dict]], str | None]:
    known: dict[tuple[str, str], tuple[dict, dict]] = {}
    while raw := stream.readline(MAX_FINGERPRINT_LINE + 1):
        if len(raw) > MAX_FINGERPRINT_LINE:
            return known, f"a fingerprint line over {MAX_FINGERPRINT_LINE} bytes"
        line = transcript_reader.decode_line(raw.decode("utf-8", "replace"))
        if (
            line is not None
            and isinstance(line.get("fingerprint"), dict)
            and isinstance(line.get("policy"), dict)
        ):
            known[(str(line.get("project")), str(line.get("session_id")))] = (
                line["fingerprint"],
                line["policy"],
            )
    return known, None


HELLO_FIELDS: dict[str, Callable[[Path], object]] = {
    "host": lambda _config_dir: socket.gethostname(),
    "platform": lambda _config_dir: local_platform(),
    "config_dir": str,
    "cc_version": lambda _config_dir: cc_version(),
    "cleanup_period_days": cleanup_period_days,
}


def remote_main(header: dict, data: dict[str, bytes], stream) -> None:
    started = time.monotonic()
    args = header.get("args") or {}
    config_dir = Path(str(args.get("config_dir", ""))).expanduser()
    hello = {key: report(config_dir) for key, report in HELLO_FIELDS.items()}
    hello["mounted_platform"] = session_record.mounted_platform(
        config_dir, str(hello["platform"])
    )
    _emit({"kind": "hello", "protocol": PROTOCOL, **hello})
    args = {**args, "cutoff": _floored_cutoff(args, hello["cleanup_period_days"])}
    counts: dict = {
        key: dict.fromkeys(DRIFT_KEYS, 0) if key == "drift" else 0 for key in COUNT_KEYS
    }
    limits = HostLimits(**(args.get("limits") or {}))
    if hasattr(signal, "alarm"):
        signal.signal(signal.SIGALRM, signal.SIG_DFL)
        signal.alarm(math.ceil(limits.read_timeout_s) + HARD_DEADLINE_GRACE_S)
    known, fault = _known(stream)
    if fault is not None:
        _emit({"kind": "gap", "gap": "protocol", "detail": fault})
        _end(counts, "not-taken")
        return
    held: list[HostLock] = []
    mechanism = "skipped"
    if not args.get("capped"):
        wait_s = limits.lock_timeout_s if args.get("data_lock") else 0
        taken = _take_locks(args, wait_s)
        if isinstance(taken, HostLock):
            _refused(taken, waited_s=wait_s)
            _end(counts, taken.mechanism)
            return
        held = taken
        mechanism = "+".join(lock.mechanism for lock in held)
        _emit({"kind": "diag", "event": "lock", "mechanism": mechanism})
    platform = str(args.get("limits_platform") or local_platform())
    prior_peak = args.get("prior_peak_rss")
    enforced = apply_limits(
        platform, limits, prior_peak=prior_peak if isinstance(prior_peak, int) else None
    )
    _emit(
        {
            "kind": "diag",
            "event": "limits",
            "platform": platform,
            "applied": enforced.applied,
            "missing": enforced.missing,
        }
    )
    meter = _Meter(
        enforced.ceiling, limits.check_every_records, started + limits.read_timeout_s
    )
    try:
        _ingest(
            IngestState(
                args, config_dir, data, known, counts, meter, limits.read_timeout_s
            )
        )
    except MemoryError:
        os._exit(BACKSTOP_EXIT)
    finally:
        for lock in held:
            lock.release()
    _end(counts, mechanism)


def _take_locks(args: dict, wait_s: float) -> list[HostLock] | HostLock:
    takes = [
        lambda: local_lock(
            str(args.get("lock_name") or LOCK_NAME),
            str(args.get("lock_platform") or sys.platform),
        )
    ]
    if args.get("data_lock"):
        takes.append(lambda: data_dir_lock(str(args["data_lock"])))
    deadline = time.monotonic() + wait_s
    while True:
        held: list[HostLock] = []
        refused = None
        for take in takes:
            lock = take()
            if not lock.acquired:
                refused = lock
                break
            held.append(lock)
        if refused is None:
            return held
        for lock in held:
            lock.release()
        remaining = deadline - time.monotonic()
        if refused.gap is not None or remaining <= 0:
            return refused
        time.sleep(min(LOCK_POLL_S, remaining))


def checked_lock_name(value: str) -> str:
    if not LOCK_NAME_RE.fullmatch(value):
        raise ValueError(
            "a lock name is 1 to 80 letters, digits, '.', '_' or '-', starting with a letter or digit"
        )
    return value


def lock_refusal(lock: HostLock, *, waited_s: float = 0) -> dict:
    if lock.gap is not None:
        return {"gap": lock.gap, "detail": lock.detail, "holder_pid": None}
    pid = f" by pid {lock.holder_pid}" if lock.holder_pid else ""
    detail = lock.detail or f"another reader holds the host lock{pid}"
    if waited_s > 0:
        detail = f"{detail}, still after waiting {waited_s:g} s"
    return {
        "gap": "lock_timeout" if waited_s > 0 else "busy",
        "detail": detail,
        "holder_pid": lock.holder_pid,
    }


def _refused(lock: HostLock, *, waited_s: float = 0) -> None:
    _emit({"kind": "gap", **lock_refusal(lock, waited_s=waited_s)})


def _end(counts: dict, lock: str) -> None:
    _emit(
        {
            "kind": "diag",
            "event": "end",
            "lock": lock,
            "peak_rss_bytes": peak_rss_bytes(),
            **counts,
        }
    )


@dataclass(frozen=True)
class RunConfig:
    store_dir: str | Path
    retry_argv: Sequence[str]
    retention_days: float
    kind: str = "ingest"
    only: Iterable[str] | None = None
    fingerprints: Callable[[SourceEntry], Iterable[dict]] | None = None
    options: dict | None = None
    source_options: Callable[[SourceEntry], dict] | None = None
    data_dir: str | Path | None = None
    lock_name: str = LOCK_NAME


def run(
    sources: Sources,
    consumer: Callable[[SourceEntry, dict], None],
    limits: HostLimits | None = None,
    *,
    config: RunConfig | None = None,
    **kwargs: Any,
) -> RunResult:
    if config is not None:
        if kwargs:
            raise TypeError("pass either config or keyword arguments, not both")
        cfg = config
    else:
        cfg = RunConfig(**kwargs)
    store_dir = cfg.store_dir
    retry_argv = cfg.retry_argv
    retention_days = cfg.retention_days
    kind = cfg.kind
    only = cfg.only
    fingerprints = cfg.fingerprints
    options = cfg.options
    source_options = cfg.source_options
    data_dir = cfg.data_dir
    lock_name = cfg.lock_name
    if kind not in RUN_KINDS:
        raise ValueError(
            f"run kind {kind!r} is not one of {', '.join(sorted(RUN_KINDS))}"
        )
    if "lock_name" in (options or {}):
        raise ValueError("pass lock_name as run()'s own parameter, not inside options")
    started = time.time()
    diagnostics_dir = Path(store_dir) / DIAGNOSTICS_DIR
    peaks = _prior_peaks(diagnostics_dir)
    cleanup = last_cleanup_days(diagnostics_dir)
    wanted = None if only is None else set(only)
    warnings = [
        f"the retry names {name!r}, which no source has"
        for name in sorted((wanted or set()) - {e.name for e in sources.all()})
    ]
    gaps: list[Gap] = []
    done: list[str] = []
    source_diags: list[dict] = []
    for entry in sources.all():
        if wanted is not None and entry.name not in wanted:
            continue
        host_limits = limits or sources.limits_for(entry.host)
        extra = source_options(entry) if source_options else {}
        if "lock_name" in extra:
            raise ValueError(
                "pass lock_name as run()'s own parameter, not inside source_options"
            )
        began = time.monotonic()
        read = read_remote(
            entry,
            fingerprints=fingerprints(entry) if fingerprints else (),
            options={
                "lock_name": lock_name,
                **(options or {}),
                **extra,
                "limits": asdict(host_limits),
                "prior_peak_rss": peaks.get(entry.name),
            },
            data_dir=str(data_dir or store_dir),
            timeout_s=host_limits.read_timeout_s,
            on_message=lambda message, entry=entry: consumer(entry, message),
        )
        elapsed = time.monotonic() - began
        if elapsed > host_limits.slow_read_s:
            warnings.append(
                f"{entry.name}: the read took {elapsed:.1f} s, past the {host_limits.slow_read_s:g} s slow-read threshold"
            )
        retry = (
            tuple(retry_argv)
            if kind == "lookup"
            else (*retry_argv, RETRY_SOURCE_FLAG, entry.name)
        )
        source_gaps = [replace(gap, retry_argv=retry) for gap in read.gaps]
        gaps.extend(source_gaps)
        if not source_gaps:
            done.append(entry.name)
        source_diags.append(
            _source_diag(
                entry, read, elapsed, len(source_gaps), cleanup.get(entry.name)
            )
        )
    path = None
    if kind == "ingest" or gaps:
        record = {
            "schema": DIAGNOSTICS_SCHEMA,
            "kind": kind,
            "started_at": iso(started),
            "finished_at": iso(time.time(), "microseconds"),
            "duration_s": round(time.time() - started, 3),
            "versions": {"protocol": PROTOCOL, "python": sys.version.split()[0]},
            "sources": source_diags,
            "gaps": [asdict(gap) for gap in gaps],
            "warnings": warnings,
        }
        path = write_diagnostics(diagnostics_dir, record, started, retention_days)
    return RunResult(tuple(gaps), path, tuple(done))


def cleanup_days(read: RemoteRead, last_cleanup: int | None) -> tuple[int, str]:
    reported = (read.hello or {}).get("cleanup_period_days")
    if _is_days(reported):
        return reported, "hello"
    if last_cleanup is not None:
        return last_cleanup, "prior-diagnostics"
    return DEFAULT_CLEANUP_DAYS, "default"


def _source_diag(
    entry: SourceEntry,
    read: RemoteRead,
    elapsed: float,
    gap_count: int,
    last_cleanup: int | None,
) -> dict:
    end = read.end or {}
    cleanup, basis = cleanup_days(read, last_cleanup)
    limits = next((d for d in read.diags if d.get("event") == "limits"), {})
    hello = read.hello or {}
    stamped = (
        session_record.provenance(entry.name, hello, entry.platform)
        if read.hello is not None
        else None
    )
    drift = end.get("drift")
    if isinstance(drift, dict):
        drift = {
            **drift,
            "platform_mismatch": int(
                stamped is not None and stamped["platform"] != entry.platform
            ),
        }
    return {
        "name": entry.name,
        "host": entry.host,
        "platform": entry.platform,
        "remote": entry.via is not None,
        "reported": {
            key: hello.get(key) for key in (*HELLO_FIELDS, "mounted_platform")
        },
        "provenance": stamped,
        "duration_s": round(elapsed, 3),
        "lock": end.get("lock"),
        **{key: end.get(key) for key in COUNT_KEYS},
        "drift": drift,
        "peak_rss": end.get("peak_rss_bytes"),
        "limits_applied": limits.get("applied", {}),
        "limits_missing": limits.get("missing", {}),
        "warnings": [
            str(d.get("message")) for d in read.diags if d.get("event") == "warning"
        ],
        "info": [str(d.get("message")) for d in read.diags if d.get("event") == "info"],
        "v1": {key: read.v1[key] for key in V1_TALLY} if read.v1 else None,
        "cleanup_period_days": cleanup,
        "cleanup_period_days_basis": basis,
        "gaps": gap_count,
    }


def _is_count(value: object) -> TypeGuard[int]:
    return isinstance(value, int) and not isinstance(value, bool) and value >= 0


def _prior_sources(diagnostics_dir: Path) -> Iterable[tuple[str, dict]]:
    for _path, record in read_diagnostics(diagnostics_dir):
        sources = record.get("sources")
        for source in sources if isinstance(sources, list) else ():
            if isinstance(source, dict) and isinstance(source.get("name"), str):
                yield str(record.get("started_at") or ""), source


def _prior_peaks(diagnostics_dir: Path) -> dict[str, int]:
    peaks: dict[str, int] = {}
    for _started, source in _prior_sources(diagnostics_dir):
        name, peak = source["name"], source.get("peak_rss")
        if isinstance(peak, int) and not isinstance(peak, bool) and peak > 0:
            peaks[name] = max(peaks.get(name, 0), peak)
    return peaks


def last_cleanup_days(diagnostics_dir: str | Path) -> dict[str, int]:
    latest: dict[str, tuple[str, int]] = {}
    for started, source in _prior_sources(Path(diagnostics_dir)):
        reported = source.get("reported")
        days = (
            reported.get("cleanup_period_days") if isinstance(reported, dict) else None
        )
        if _is_days(days) and started >= latest.get(source["name"], ("", 0))[0]:
            latest[source["name"]] = (started, days)
    return {name: days for name, (_started, days) in latest.items()}


def host_locks(
    data_dir: str | Path | None, lock_name: str = LOCK_NAME, *, wait_s: float = 0
) -> list[HostLock] | HostLock:
    data_lock = None if data_dir is None else str(Path(data_dir) / DATA_LOCK_FILE)
    return _take_locks({"data_lock": data_lock, "lock_name": lock_name}, wait_s)
