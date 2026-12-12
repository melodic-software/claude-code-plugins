# test-scope: plugins/session-flow/lib/state-key.sh plugins/session-flow/vendor/gitleaks/gitleaks-rules.json plugins/session-flow/skills/audit-sessions/scripts/tests/fixtures/multi/*

from __future__ import annotations

import json
import os
import shutil
import sys
import time
from pathlib import Path

import pytest
import session_record
import transcript_run
import transcript_sources
from test_transcript_run import (
    FAKE_CC_VERSION,
    HELLO,
    SH_VIA,
    data_dir,
    entry,
    lock_options,
    make_host,
)
from transcript_sources import SourceEntry

MIB = 1024 * 1024
RETRY = ("collect.py", "collect")


@pytest.fixture
def host(tmp_path, monkeypatch):
    return make_host(tmp_path, monkeypatch)


def sources_of(*entries: SourceEntry, **limits) -> transcript_sources.Sources:
    return transcript_sources.Sources(
        entries, "file", transcript_sources.HostLimits(**limits)
    )


def add_bulk_session(config: Path, mib: int) -> None:
    """A session after the fixture's two whose one record is `mib` MiB of empty JSON lists.

    Each three-byte `[],` parses to a list object of about 64 bytes, so a small file grows the
    reader by some twenty times its size within one record.
    """
    blob = "[" + ",".join(["[]"] * (mib * MIB // 3)) + "]"
    record = '{"type": "fixture-bulk", "blob": ' + blob + "}"
    (config / "projects" / "-work-repo" / "sess-z-bulk.jsonl").write_text(
        record + "\n", encoding="utf-8"
    )


def baseline_peak(config: Path, tmp_path: Path) -> int:
    """The reader's peak resident memory over the fixture's two sessions, from a first run's diagnostics."""
    result, _ = collect(sources_of(entry(config, None)), tmp_path)
    peak = source_diag(diagnostics(result), "host-a-wsl")["peak_rss"]
    assert isinstance(peak, int) and peak > 0
    return peak


def collect(sources, tmp_path: Path, **kwargs):
    seen: list[tuple[str, str]] = []
    result = transcript_run.run(
        sources,
        lambda source, message: (
            seen.append((source.name, message["session_id"]))
            if message["kind"] == "record"
            else None
        ),
        store_dir=tmp_path / "store",
        data_dir=data_dir(tmp_path),
        retry_argv=RETRY,
        options=kwargs.pop("options", {}),
        lock_name=lock_options(tmp_path)["lock_name"],
        retention_days=kwargs.pop("retention_days", 0),
        **kwargs,
    )
    return result, seen


def diagnostics(result) -> dict:
    assert result.diagnostics_path is not None, "the run wrote no diagnostics record"
    record = json.loads(Path(result.diagnostics_path).read_text(encoding="utf-8"))
    assert record["schema"] == "transcript-run.diagnostics/v1"
    return record


def source_diag(record: dict, name: str) -> dict:
    return next(source for source in record["sources"] if source["name"] == name)


class _SameSecondClock:
    """`time` for transcript_run with `time()` stepping 1 ms at a time inside one wall-clock second."""

    def __init__(self) -> None:
        self.now = 1_790_000_000.1

    def time(self) -> float:
        self.now += 0.001
        return self.now

    def __getattr__(self, name):
        return getattr(time, name)


@pytest.mark.skipif(sys.platform == "win32", reason="the failing via is a POSIX shell")
def test_run_status_takes_the_later_of_two_runs_in_one_second(
    host, tmp_path, monkeypatch
):
    config, _ = host
    run_ids = iter(["f" * 12, "0" * 12])
    monkeypatch.setattr(
        transcript_sources.secrets, "token_hex", lambda _n: next(run_ids)
    )
    monkeypatch.setattr(transcript_run, "time", _SameSecondClock())
    clean, _ = collect(sources_of(entry(config, None)), tmp_path)
    failed, _ = collect(sources_of(entry(config, ("sh", "-c", "exit 255"))), tmp_path)
    assert ([g.kind for g in clean.gaps], [g.kind for g in failed.gaps]) == (
        [],
        ["unreachable"],
    )
    status = transcript_sources.run_status(tmp_path / "store" / "diagnostics")
    assert status.path == Path(failed.diagnostics_path), (
        "the run that finished last is the latest, whatever its file name"
    )
    assert [g["kind"] for g in status.gaps] == ["unreachable"]


def test_ceiling_partial(host, tmp_path):
    config, _ = host
    ceiling = baseline_peak(config, tmp_path) + 6 * MIB
    add_bulk_session(config, 2)
    sources = sources_of(
        entry(config, None),
        memory_bytes=ceiling,
        check_every_records=1,
        backstop_ratio=64,
    )
    result, seen = collect(sources, tmp_path)
    assert [(g.kind, g.source) for g in result.gaps] == [("partial", "host-a-wsl")]
    assert sorted(session for _, session in seen) == ["sess-a1", "sess-a2"], (
        "records finished before the ceiling are kept"
    )
    assert result.exit_code == 1
    assert (
        source_diag(diagnostics(result), "host-a-wsl")["limits_applied"]["memory_bytes"]
        == ceiling
    )


def test_ceiling_from_prior_peak(host, tmp_path):
    config, _ = host
    seeded = tmp_path / "store" / "diagnostics" / "2026-11-01-seed.json"
    seeded.parent.mkdir(parents=True)
    seeded.write_text(
        json.dumps(
            {
                "schema": "transcript-run.diagnostics/v1",
                "sources": [{"name": "host-a-wsl", "peak_rss": 123_456_789}],
            }
        ),
        encoding="utf-8",
    )
    baseline, _ = collect(sources_of(entry(config, None)), tmp_path)
    applied = source_diag(diagnostics(baseline), "host-a-wsl")["limits_applied"]
    assert (applied["memory_bytes"], applied["memory_basis"]) == (
        185_185_183,
        "prior-peak",
    ), "1.5 times the seeded peak"

    capped, _ = collect(
        sources_of(entry(config, None), memory_bytes=100_000_000), tmp_path
    )
    applied = source_diag(diagnostics(capped), "host-a-wsl")["limits_applied"]
    assert applied["memory_bytes"] == 100_000_000, (
        "a prior peak never lifts the ceiling past the configured limit"
    )


@pytest.mark.skipif(
    not sys.platform.startswith("linux"), reason="RLIMIT_AS is enforced on Linux only"
)
def test_backstop_kill(host, tmp_path):
    config, _ = host
    ceiling = baseline_peak(config, tmp_path) + 6 * MIB
    other = tmp_path / "host-b" / "config"
    shutil.copytree(config, other)
    add_bulk_session(config, 4)
    first = entry(config, None)
    second = SourceEntry(
        name="host-b-wsl",
        host="host-b",
        platform="wsl",
        config_dir=str(other),
        via=SH_VIA,
    )
    sources = sources_of(
        first, second, memory_bytes=ceiling, check_every_records=10**9, backstop_ratio=1
    )
    result, seen = collect(sources, tmp_path)
    assert [(g.kind, g.source) for g in result.gaps] == [
        ("backstop_kill", "host-a-wsl")
    ]
    assert sorted(seen) == [
        ("host-a-wsl", "sess-a1"),
        ("host-a-wsl", "sess-a2"),
        ("host-b-wsl", "sess-a1"),
        ("host-b-wsl", "sess-a2"),
    ], "the run goes on to the next source after the backstop kill"
    assert result.exit_code == 1


def test_off_unix_limits(host, tmp_path):
    config, _ = host
    options = {"limits_platform": "windows"}
    result, seen = collect(
        sources_of(entry(config, None), slow_read_s=1e-6), tmp_path, options=options
    )
    assert result.gaps == () and len(seen) == 2
    record = diagnostics(result)
    source = source_diag(record, "host-a-wsl")
    assert {"cpu_priority", "disk_priority", "backstop"} <= set(
        source["limits_missing"]
    )
    assert source["limits_applied"]["check_every_records"] == 5000
    assert source["limits_applied"]["memory_basis"] == "fraction-of-physical"
    assert [w for w in record["warnings"] if "host-a-wsl" in w and "slow" in w], record[
        "warnings"
    ]

    starved, kept = collect(
        sources_of(entry(config, None), memory_bytes=1), tmp_path, options=options
    )
    assert ([g.kind for g in starved.gaps], kept) == (["partial"], []), (
        "off Unix the memory check still stops the read"
    )


@pytest.mark.skipif(
    sys.platform == "win32", reason="the flaky via is a POSIX shell script"
)
def test_retry_reads_only_gaps(host, tmp_path):
    config, _ = host
    flaky = tmp_path / "bin" / "flaky-via"
    flaky.write_text(
        f'#!/bin/sh\nshift\nif [ ! -e "{tmp_path}/up" ]; then touch "{tmp_path}/up"; exit 255; fi\nexec sh -c "$1"\n',
        encoding="utf-8",
    )
    flaky.chmod(0o755)
    remote = SourceEntry(
        name="host-b-wsl",
        host="host-b",
        platform="wsl",
        config_dir=str(config),
        via=(str(flaky), "host-b"),
    )
    sources = sources_of(entry(config, None), remote)
    first, seen = collect(sources, tmp_path)
    assert [(g.kind, g.source) for g in first.gaps] == [("unreachable", "host-b-wsl")]
    assert {name for name, _ in seen} == {"host-a-wsl"}
    retry = first.gaps[0].retry_argv
    assert retry == (*RETRY, "--source", "host-b-wsl")
    only = [retry[i + 1] for i, arg in enumerate(retry) if arg == "--source"]
    again, seen_again = collect(sources, tmp_path, only=only)
    assert again.gaps == () and again.exit_code == 0
    assert sorted(seen_again) == [
        ("host-b-wsl", "sess-a1"),
        ("host-b-wsl", "sess-a2"),
    ], "the retry reads only the gap's source"
    assert again.sources_done == ("host-b-wsl",)


@pytest.mark.skipif(
    sys.platform == "win32", reason="the hung via is a POSIX shell script"
)
@pytest.mark.parametrize(
    ("says_hello", "kind"), [(False, "unreachable"), (True, "partial")]
)
def test_wall_time_limit_kills_a_hung_via(tmp_path, says_hello, kind):
    hung = tmp_path / "hung-via"
    hello = f"printf '%s\\n' '{HELLO}'\n" if says_hello else ""
    hung.write_text(f"#!/bin/sh\ncat >/dev/null\n{hello}sleep 120\n", encoding="utf-8")
    hung.chmod(0o755)
    source = SourceEntry(
        name="host-b-wsl",
        host="host-b",
        platform="wsl",
        config_dir=str(tmp_path),
        via=(str(hung), "host-b"),
    )
    started = time.monotonic()
    result, _ = collect(sources_of(source, read_timeout_s=0.2), tmp_path)
    assert time.monotonic() - started < 30, (
        "the hung via (and the sleep it started) must be killed at the wall-time limit"
    )
    assert [(g.kind, g.source) for g in result.gaps] == [(kind, "host-b-wsl")]
    assert result.gaps[0].retry_argv == (*RETRY, "--source", "host-b-wsl")


def test_lookup_writes_diagnostics_only_for_a_gap(host, tmp_path):
    config, _ = host
    clean, _ = collect(sources_of(entry(config, None)), tmp_path, kind="lookup")
    assert (clean.gaps, clean.diagnostics_path) == ((), None)
    assert not (tmp_path / "store" / "diagnostics").exists(), (
        "a clean lookup writes nothing"
    )
    missing = SourceEntry(
        name="host-b-wsl",
        host="host-b",
        platform="wsl",
        config_dir=str(config),
        via=(str(tmp_path / "no-such-via"),),
    )
    gapped, _ = collect(sources_of(missing), tmp_path, kind="lookup")
    assert diagnostics(gapped)["kind"] == "lookup"
    assert gapped.gaps[0].retry_argv == RETRY, (
        "a lookup's retry is the same invocation, verbatim"
    )


def test_diagnostics_past_retention_are_pruned(host, tmp_path):
    config, _ = host
    diag_dir = tmp_path / "store" / "diagnostics"
    diag_dir.mkdir(parents=True)
    old, orphan = (
        diag_dir / "2020-01-01-old.json",
        diag_dir / "2020-01-01-crashed.json.tmp",
    )
    for path in (old, orphan):
        path.write_text("{}", encoding="utf-8")
    aged = time.time() - 200 * 86400
    os.utime(old, (aged, aged))
    hours_ago = time.time() - 2 * 3600
    os.utime(orphan, (hours_ago, hours_ago))

    kept, _ = collect(sources_of(entry(config, None)), tmp_path, retention_days=0)
    assert old.exists(), "a store retention of 0 keeps every record"
    assert not orphan.exists(), (
        "a staging file a crashed write left behind is pruned whatever the retention"
    )

    result, _ = collect(sources_of(entry(config, None)), tmp_path, retention_days=180)
    assert not old.exists(), (
        "a record older than the store's 180-day retention is pruned"
    )
    assert (
        Path(kept.diagnostics_path).exists() and Path(result.diagnostics_path).exists()
    )


def test_reader_stops_at_its_own_deadline(host, tmp_path):
    config, _ = host
    options = {**lock_options(tmp_path), "limits": {"read_timeout_s": 1e-6}}
    read = transcript_run.read_remote(
        entry(config, SH_VIA), options=options, timeout_s=None
    )
    assert ([g.kind for g in read.gaps], read.records) == (["partial"], []), (
        "the reader enforces read_timeout_s with no caller timer"
    )
    assert read.end is not None and read.returncode == 0, (
        "the reader ends its stream and exits on its own"
    )
    relock = transcript_run.local_lock(options["lock_name"])
    relock.release()
    assert relock.acquired, "the reader released its host lock when it stopped"


class CountingMeter:
    def __init__(self, stop_at_tick: int | None = None) -> None:
        self.checks = self.ticks = 0
        self.stop_at_tick = stop_at_tick

    def check(self) -> None:
        self.checks += 1

    def tick(self) -> None:
        self.ticks += 1
        if self.ticks == self.stop_at_tick:
            raise transcript_run.CeilingReached(0)


def build_with(meter: CountingMeter, main: Path) -> dict:
    import redact

    return session_record.build_record(
        main,
        [],
        session_record.fingerprint(main, []),
        version="test",
        digest="d",
        redactor=redact.load_redactor(),
        identity=session_record.RepoIdentity(on_warn=lambda _m: None),
        excerpt_chars=240,
        excerpt_words=60,
        meter=meter,
    )


def test_build_record_meters_through_the_meter_it_is_given(host):
    config, _ = host
    main = config / "projects" / "-work-repo" / "sess-a2.jsonl"
    meter = CountingMeter()
    build_with(meter, main)
    assert (meter.checks, meter.ticks) == (1, 3), (
        "one file checked, and a tick for each of its three good lines"
    )
    with pytest.raises(transcript_run.CeilingReached):
        build_with(CountingMeter(stop_at_tick=2), main)


def test_diagnostics_carry_drift_counts(host, tmp_path):
    config, _ = host
    result, _ = collect(sources_of(entry(config, None)), tmp_path)
    drift = source_diag(diagnostics(result), "host-a-wsl")["drift"]
    assert set(drift) == {"bad_lines", "incomplete", "unknown", "platform_mismatch"}
    assert drift["bad_lines"] == 1, "sess-a2 holds one line that is not JSON"


def test_same_size_rerun_after_a_recorded_peak_is_not_partial(host, tmp_path):
    config, _ = host
    baseline_peak(config, tmp_path)
    rerun, seen = collect(sources_of(entry(config, None)), tmp_path)
    assert (rerun.gaps, len(seen)) == ((), 2), (
        "a rerun of the same sessions must fit under a ceiling taken from its own peak"
    )
    assert (
        source_diag(diagnostics(rerun), "host-a-wsl")["limits_applied"]["memory_basis"]
        == "prior-peak"
    )


def test_mounted_platform_is_windows_only_for_a_wsl_reader_under_the_automount_root(
    tmp_path,
):
    mount = tmp_path / "mnt"
    under = mount / "c" / "Users" / "someone" / ".claude"
    under.mkdir(parents=True)
    elsewhere = tmp_path / "home" / ".claude"
    elsewhere.mkdir(parents=True)
    assert session_record.mounted_platform(under, "wsl", str(mount)) == "windows"
    assert session_record.mounted_platform(elsewhere, "wsl", str(mount)) is None
    assert session_record.mounted_platform(under, "linux", str(mount)) is None, (
        "only a WSL reader sees Windows drives there"
    )
    assert session_record.mounted_platform(mount, "wsl", str(mount)) is None, (
        "the root itself is no drive"
    )


READER = {
    "host": "host-a",
    "platform": "wsl",
    "config_dir": "/mnt/c/Users/someone/.claude",
    "cc_version": FAKE_CC_VERSION,
}


@pytest.mark.parametrize(
    ("declared", "mounted", "stamped_platform", "stamped_cc"),
    [
        ("windows", "windows", "windows", None),
        ("windows", None, "wsl", FAKE_CC_VERSION),
        ("wsl", None, "wsl", FAKE_CC_VERSION),
    ],
    ids=["windows-through-the-mount", "windows-not-under-the-mount", "same-platform"],
)
def test_provenance_of_a_source_read_through_another_platforms_mount(
    declared, mounted, stamped_platform, stamped_cc
):
    hello = {**READER, "mounted_platform": mounted}
    assert session_record.provenance("host-a-src", hello, declared) == {
        "source": "host-a-src",
        "host": "host-a",
        "platform": stamped_platform,
        "config_dir": READER["config_dir"],
        "cc_version": stamped_cc,
    }


@pytest.mark.skipif(
    sys.platform == "win32", reason="the scripted reader is a POSIX shell script"
)
@pytest.mark.parametrize(
    ("declared", "mounted", "mismatch"),
    [("windows", "windows", 0), ("windows", None, 1), ("wsl", None, 0)],
)
def test_diagnostics_keep_the_readers_report_and_count_a_platform_mismatch(
    tmp_path, declared, mounted, mismatch
):
    hello = json.dumps(
        {
            "kind": "hello",
            "protocol": 1,
            **READER,
            "cleanup_period_days": 30,
            "mounted_platform": mounted,
        }
    )
    end = json.dumps(
        {
            "kind": "diag",
            "event": "end",
            "drift": {"bad_lines": 0, "incomplete": 0, "unknown": 0},
        }
    )
    reader = tmp_path / "scripted-reader"
    reader.write_text(
        f"#!/bin/sh\ncat >/dev/null\nprintf '%s\\n' '{hello}' '{end}'\n",
        encoding="utf-8",
    )
    reader.chmod(0o755)
    source = SourceEntry(
        name="host-a-src",
        host="host-a",
        platform=declared,
        config_dir=READER["config_dir"],
        via=(str(reader), "host-a"),
    )
    result, _ = collect(sources_of(source), tmp_path)
    diag = source_diag(diagnostics(result), "host-a-src")
    assert diag["drift"]["platform_mismatch"] == mismatch
    assert (diag["reported"]["platform"], diag["reported"]["cc_version"]) == (
        "wsl",
        FAKE_CC_VERSION,
    ), "the reader's own report is kept"
    assert diag["provenance"] == session_record.provenance(
        "host-a-src", json.loads(hello), declared
    )


def test_the_child_hello_reports_its_own_platform(host, tmp_path):
    config, _ = host
    options = {
        **lock_options(tmp_path),
        "reader_platform": "windows",
        "automount_root": str(tmp_path),
    }
    read = transcript_run.read_remote(
        entry(config, None), options=options, data_dir=data_dir(tmp_path)
    )
    assert read.hello["platform"] == transcript_sources.local_platform(), (
        "no header arg rewrites the reader's self-report"
    )
    assert read.hello["mounted_platform"] is None


def test_run_takes_the_lock_name_only_as_its_parameter(host, tmp_path):
    config, _ = host
    with pytest.raises(ValueError, match="lock_name"):
        collect(
            sources_of(entry(config, None)),
            tmp_path,
            options={"lock_name": "elsewhere"},
        )
    with pytest.raises(ValueError, match="lock_name"):
        collect(
            sources_of(entry(config, None)),
            tmp_path,
            source_options=lambda _entry: {"lock_name": "elsewhere"},
        )
