# test-scope: plugins/session-flow/lib/state-key.sh plugins/session-flow/vendor/gitleaks/gitleaks-rules.json plugins/session-flow/skills/audit-sessions/scripts/tests/fixtures/multi/*

from __future__ import annotations

import json
import os
import shutil
import subprocess
import sys
import threading
import time
from pathlib import Path

import pytest
import session_record
import transcript_run
from conftest import FIXTURES, PLUGIN_SCRIPTS
from transcript_sources import SourceEntry

for _leaked_git_var in ("GIT_DIR", "GIT_WORK_TREE", "GIT_CONFIG"):
    os.environ.pop(_leaked_git_var, None)
os.environ.setdefault("GIT_CONFIG_GLOBAL", os.devnull)
os.environ["GIT_CONFIG_NOSYSTEM"] = "1"
del _leaked_git_var

STATE_KEY = PLUGIN_SCRIPTS.parent / "lib" / "state-key.sh"
FAKE_CC_VERSION = "9.9.9"
SH_VIA = ("sh", "-c")


def make_host(tmp_path, monkeypatch):
    """An invented host's configuration directory holding the multi fixture's two proj-a sessions."""
    work = tmp_path / "work" / "repo"
    work.mkdir(parents=True)
    config = tmp_path / "host-a" / "config"
    project = config / "projects" / "-work-repo"
    shutil.copytree(FIXTURES / "multi" / "proj-a", project)
    for path in project.rglob("*.jsonl"):
        text = path.read_text(encoding="utf-8").replace(
            "__CWD_A__", json.dumps(str(work))[1:-1]
        )
        path.write_text(text, encoding="utf-8", newline="\n")
    (config / "settings.json").write_text(
        json.dumps({"cleanupPeriodDays": 14}), encoding="utf-8"
    )
    bin_dir = tmp_path / "bin"
    bin_dir.mkdir()
    (bin_dir / "claude").write_text(
        f"#!/bin/sh\necho '{FAKE_CC_VERSION} (Claude Code)'\n", encoding="utf-8"
    )
    (bin_dir / "claude").chmod(0o755)
    monkeypatch.setenv("PATH", f"{bin_dir}{os.pathsep}{os.environ['PATH']}")
    return config, work


@pytest.fixture
def host(tmp_path, monkeypatch):
    return make_host(tmp_path, monkeypatch)


def snapshot(*roots: Path) -> dict[str, tuple[int, int]]:
    return {
        str(path): (path.stat().st_size, path.stat().st_mtime_ns)
        for root in roots
        for path in [root, *root.rglob("*")]
    }


def entry(config: Path, via: tuple[str, ...] | None) -> SourceEntry:
    return SourceEntry(
        name="host-a-wsl",
        host="host-a",
        platform="wsl",
        config_dir=str(config),
        via=via,
    )


def data_dir(tmp_path: Path) -> str:
    path = tmp_path / "data"
    path.mkdir(exist_ok=True)
    return str(path)


NO_WAIT = {"limits": {"lock_timeout_s": 0}}


def lock_options(tmp_path: Path) -> dict:
    return {"lock_name": f"transcript-run-test-{os.getpid()}-{tmp_path.name}"}


def held(records: list[dict]) -> list[dict]:
    """What a caller that stored these records sends back: each fingerprint with its stored policy."""
    return [
        {
            "project": r["project"],
            "session_id": r["session_id"],
            "fingerprint": r["record"]["fingerprint"],
            "policy": session_record.stored_policy(r["record"]),
        }
        for r in records
    ]


def probe_twice(config: Path, work: Path, via, options: dict, data: str) -> None:
    before = snapshot(config, work)
    first = transcript_run.read_remote(
        entry(config, via), options=options, data_dir=data
    )
    assert first.gaps == [], first.gaps
    assert first.hello["protocol"] == 1
    assert first.hello["cleanup_period_days"] == 14
    assert first.hello["cc_version"] == FAKE_CC_VERSION
    assert sorted(r["session_id"] for r in first.records) == ["sess-a1", "sess-a2"]
    assert snapshot(config, work) == before, (
        "the reading child changed the host's files"
    )

    known = held(first.records)
    second = transcript_run.read_remote(
        entry(config, via), fingerprints=known, options=options, data_dir=data
    )
    assert (second.gaps, second.records) == ([], [])
    assert second.end["skipped_unchanged"] == 2
    assert snapshot(config, work) == before, "the second read changed the host's files"


def test_probe_empty_via(host, tmp_path):
    config, work = host
    probe_twice(config, work, None, lock_options(tmp_path), data_dir(tmp_path))


def test_probe_sh_via(host, tmp_path):
    config, work = host
    probe_twice(config, work, SH_VIA, lock_options(tmp_path), data_dir(tmp_path))


@pytest.mark.skipif(
    sys.platform == "win32", reason="the broken python3 is a POSIX shell script"
)
def test_local_read_does_not_need_python3_on_path(host, tmp_path):
    config, _ = host
    broken = tmp_path / "bin" / "python3"
    broken.write_text("#!/bin/sh\nexit 127\n", encoding="utf-8")
    broken.chmod(0o755)
    read = transcript_run.read_remote(
        entry(config, None), data_dir=data_dir(tmp_path), options=lock_options(tmp_path)
    )
    assert (read.gaps, len(read.records)) == ([], 2), (
        "a local read runs this interpreter, not whatever python3 PATH finds"
    )


def test_remote_repo_identity(host, tmp_path):
    config, work = host
    subprocess.run([shutil.which("git") or "git", "init", "-q", str(work)], check=True)  # noqa: S603 -- test fixture runs trusted subprocess argv
    local = subprocess.run(  # noqa: S603 -- test fixture runs trusted subprocess argv
        [shutil.which("bash") or "bash", str(STATE_KEY), "--root", str(work)],
        capture_output=True,
        text=True,
        check=True,
    )
    identity, worktree = local.stdout.strip().rsplit("/", 1)

    read = transcript_run.read_remote(
        entry(config, SH_VIA), options=lock_options(tmp_path)
    )
    assert read.gaps == []
    pairs = {
        (r["record"]["repo_identity"], r["record"]["worktree"]) for r in read.records
    }
    assert pairs == {(identity, worktree)}, (
        "repo identity must come from the shipped state-key.sh text"
    )


def test_redaction_rules_shipped(host, tmp_path):
    config, _ = host
    rules = json.loads(
        (
            PLUGIN_SCRIPTS.parent / "vendor" / "gitleaks" / "gitleaks-rules.json"
        ).read_text(encoding="utf-8")
    )
    read = transcript_run.read_remote(
        entry(config, SH_VIA), options=lock_options(tmp_path)
    )
    assert read.gaps == []
    for message in read.records:
        redaction = message["record"]["redaction"]
        assert (redaction["rules_loaded"], redaction["excerpts_suppressed"]) == (
            len(rules["rules"]),
            False,
        )


def wait_for(child: subprocess.Popen, predicate) -> list[dict]:
    """The child's messages up to the first one `predicate` accepts; the child is killed after 30 s."""
    deadline = threading.Timer(30, child.kill)
    deadline.start()
    seen: list[dict] = []
    try:
        for raw in child.stdout:
            seen.append(json.loads(raw))
            if predicate(seen[-1]):
                return seen
    finally:
        deadline.cancel()
    raise AssertionError(
        f"the reader never sent the awaited message (exit {child.wait()}): {seen}"
    )


def rest(child: subprocess.Popen) -> list[dict]:
    if not child.stdin.closed:
        child.stdin.close()
    out = [json.loads(raw) for raw in child.stdout]
    assert child.wait(timeout=60) == 0
    return out


def test_busy_gap_has_pid(host, tmp_path):
    config, _ = host
    options = lock_options(tmp_path)
    lock = transcript_run.local_lock(options["lock_name"])
    assert lock.acquired
    try:
        second = transcript_run.read_remote(
            entry(config, None),
            data_dir=data_dir(tmp_path),
            options={**options, **NO_WAIT},
        )
    finally:
        lock.release()
    assert [(g.kind, g.holder_pid) for g in second.gaps] == [("busy", os.getpid())]
    assert second.records == []


@pytest.mark.skipif(
    not sys.platform.startswith("linux"),
    reason="the abstract-socket lock is Linux only",
)
def test_local_reader_waits_for_the_host_lock(host, tmp_path):
    config, _ = host
    options = {**lock_options(tmp_path), "limits": {"lock_timeout_s": 30}}
    lock = transcript_run.local_lock(options["lock_name"])
    assert lock.acquired
    releaser = threading.Timer(1.0, lock.release)
    releaser.start()
    try:
        read = transcript_run.read_remote(
            entry(config, None), data_dir=data_dir(tmp_path), options=options
        )
    finally:
        releaser.join()
    assert (read.gaps, len(read.records)) == ([], 2), (
        "a local reader waits for a lock released within lock_timeout_s"
    )


@pytest.mark.skipif(
    not sys.platform.startswith("linux"),
    reason="the abstract-socket lock is Linux only",
)
def test_local_reader_gives_up_at_lock_timeout(host, tmp_path):
    config, _ = host
    options = {**lock_options(tmp_path), "limits": {"lock_timeout_s": 0.5}}
    lock = transcript_run.local_lock(options["lock_name"])
    assert lock.acquired
    started = time.monotonic()
    try:
        read = transcript_run.read_remote(
            entry(config, None), data_dir=data_dir(tmp_path), options=options
        )
    finally:
        lock.release()
    assert time.monotonic() - started >= 0.5, "the reader waited out lock_timeout_s"
    assert [(g.kind, g.holder_pid) for g in read.gaps] == [
        ("lock_timeout", os.getpid())
    ]
    assert read.records == []


@pytest.mark.skipif(
    sys.platform == "win32", reason="the gated bash is a POSIX shell script"
)
def test_two_remote_readers(host, tmp_path):
    config, _ = host
    options = lock_options(tmp_path)
    gate, release = tmp_path / "gate", tmp_path / "release"
    gate.mkdir()
    (gate / "bash").write_text(
        f'#!/bin/sh\nwhile [ ! -e "{release}" ]; do sleep 0.05; done\nexec {shutil.which("bash")} "$@"\n',
        encoding="utf-8",
    )
    (gate / "bash").chmod(0o755)
    env = {**os.environ, "PATH": f"{gate}{os.pathsep}{os.environ['PATH']}"}
    first = subprocess.Popen(  # noqa: S603 -- test fixture runs trusted subprocess argv
        transcript_run.command(None),
        stdin=subprocess.PIPE,
        stdout=subprocess.PIPE,
        env=env,
    )
    first.stdin.write(transcript_run.manifest({"config_dir": str(config), **options}))
    first.stdin.close()
    try:
        wait_for(first, lambda m: m.get("event") == "lock")
        second = transcript_run.read_remote(entry(config, SH_VIA), options=options)
    finally:
        release.touch()
        held_out = rest(first)
    assert ([g.kind for g in second.gaps], second.records) == (["busy"], [])
    assert sorted(m["session_id"] for m in held_out if m["kind"] == "record") == [
        "sess-a1",
        "sess-a2",
    ]


def test_stalled_caller_holds_no_lock(host, tmp_path):
    config, _ = host
    options = lock_options(tmp_path)
    stalled = subprocess.Popen(  # noqa: S603 -- test fixture runs trusted subprocess argv
        transcript_run.command(None), stdin=subprocess.PIPE, stdout=subprocess.PIPE
    )
    stalled.stdin.write(transcript_run.manifest({"config_dir": str(config), **options}))
    stalled.stdin.flush()
    try:
        wait_for(stalled, lambda m: m["kind"] == "hello")
        second = transcript_run.read_remote(
            entry(config, None), data_dir=data_dir(tmp_path), options=options
        )
    finally:
        late = rest(stalled)
    assert (second.gaps, len(second.records)) == ([], 2), (
        "a reader still waiting on its stdin must not hold the host lock"
    )
    assert len([m for m in late if m["kind"] == "record"]) == 2


@pytest.mark.parametrize(
    "change",
    [{"collector_digest": "digest-2"}, {"excerpt_chars": 100}, {"excerpt_words": 5}],
)
def test_changed_policy_reingests(host, tmp_path, change):
    config, _ = host
    options = {**lock_options(tmp_path), "collector_digest": "digest-1"}
    first = transcript_run.read_remote(
        entry(config, None), data_dir=data_dir(tmp_path), options=options
    )
    assert first.gaps == [] and len(first.records) == 2
    same = transcript_run.read_remote(
        entry(config, None),
        data_dir=data_dir(tmp_path),
        fingerprints=held(first.records),
        options=options,
    )
    assert same.records == []
    changed = transcript_run.read_remote(
        entry(config, None),
        data_dir=data_dir(tmp_path),
        fingerprints=held(first.records),
        options={**options, **change},
    )
    assert changed.gaps == [] and len(changed.records) == 2, (
        "a record built under another policy must be rebuilt"
    )


def test_oversize_fingerprint_line_is_a_protocol_gap(host, tmp_path):
    config, _ = host
    huge = {
        "project": "x" * (transcript_run.MAX_FINGERPRINT_LINE + 1),
        "session_id": "s",
        "fingerprint": {},
        "policy": {},
    }
    read = transcript_run.read_remote(
        entry(config, None),
        data_dir=data_dir(tmp_path),
        fingerprints=[huge],
        options=lock_options(tmp_path),
    )
    assert ([g.kind for g in read.gaps], read.records) == (["protocol"], [])


def test_oversize_message_is_a_protocol_gap(host, tmp_path, monkeypatch):
    config, _ = host
    monkeypatch.setattr(transcript_run, "MAX_MESSAGE_BYTES", 1000)
    read = transcript_run.read_remote(
        entry(config, None), data_dir=data_dir(tmp_path), options=lock_options(tmp_path)
    )
    assert ([g.kind for g in read.gaps], read.records) == (["protocol"], [])


@pytest.mark.skipif(
    os.name != "posix" or os.geteuid() == 0,
    reason="needs POSIX permissions a non-root user cannot bypass",
)
def test_unreadable_session_gap_names_only_the_exception_type(host, tmp_path):
    config, _ = host
    locked = next((config / "projects").glob("*/sess-a2.jsonl"))
    locked.chmod(0)
    try:
        read = transcript_run.read_remote(
            entry(config, None),
            data_dir=data_dir(tmp_path),
            options=lock_options(tmp_path),
        )
    finally:
        locked.chmod(0o644)
    assert [(g.kind, g.detail) for g in read.gaps] == [
        ("unreadable", "a session could not be read (PermissionError)")
    ]
    assert [r["session_id"] for r in read.records] == ["sess-a1"]


@pytest.mark.skipif(
    sys.platform == "win32", reason="the cd-ing via is a POSIX shell script"
)
@pytest.mark.parametrize("via_kind", ["empty", "cd"])
def test_planted_module_in_the_child_cwd_is_not_imported(
    host, tmp_path, monkeypatch, via_kind
):
    config, _ = host
    plant, marker = tmp_path / "plant", tmp_path / "planted-json-ran"
    plant.mkdir()
    (plant / "json.py").write_text(
        f"open({str(marker)!r}, 'w').close()\n", encoding="utf-8"
    )
    via = None
    if via_kind == "empty":
        monkeypatch.chdir(plant)
    else:
        cd_via = tmp_path / "bin" / "cd-via"
        cd_via.write_text(
            f'#!/bin/sh\nshift\ncd "{plant}" || exit 255\nexec sh -c "$1"\n',
            encoding="utf-8",
        )
        cd_via.chmod(0o755)
        via = (str(cd_via), "host-a")
    read = transcript_run.read_remote(
        entry(config, via), data_dir=data_dir(tmp_path), options=lock_options(tmp_path)
    )
    assert read.gaps == [] and len(read.records) == 2
    assert not marker.exists(), (
        "a json.py in the reader's working directory ran before the loader"
    )


def test_data_dir_lock_follows_no_symlink(tmp_path):
    target = tmp_path / "target"
    target.write_text("untouched", encoding="utf-8")
    (tmp_path / transcript_run.DATA_LOCK_FILE).symlink_to(target)
    lock = transcript_run.data_dir_lock(str(tmp_path / transcript_run.DATA_LOCK_FILE))
    assert (lock.acquired, lock.gap) == (False, "unreadable")
    assert target.read_text(encoding="utf-8") == "untouched"


def test_imports_without_fcntl_resource(tmp_path):
    probe = (
        "import sys\n"
        "sys.modules['fcntl'] = None\n"
        "sys.modules['resource'] = None\n"
        f"sys.path.insert(0, {str(PLUGIN_SCRIPTS)!r})\n"
        "import transcript_run\n"
        f"lock = transcript_run.local_lock({lock_options(tmp_path)['lock_name']!r}, platform='win32')\n"
        "print(lock.mechanism, lock.acquired, transcript_run.peak_rss_bytes())\n"
    )
    done = subprocess.run(  # noqa: S603 -- test fixture runs trusted subprocess argv
        [sys.executable, "-c", probe], capture_output=True, text=True, timeout=60
    )
    assert done.returncode == 0, done.stderr
    mechanism, acquired, peak = done.stdout.split()
    assert (mechanism, acquired) == ("missing", "True")
    if sys.platform.startswith("linux") or sys.platform == "win32":
        assert int(peak) > 0, (
            "Linux reads the peak from /proc and Windows from K32GetProcessMemoryInfo, neither through resource"
        )
    else:
        assert peak == "None", (
            "with no /proc and no resource module there is no peak to report"
        )


@pytest.mark.skipif(
    sys.platform == "win32", reason="the fake ssh is a POSIX shell script"
)
def test_via_runs_the_loader_as_one_shell_command(host, tmp_path):
    config, _ = host
    fake_ssh = tmp_path / "bin" / "fake-ssh"
    fake_ssh.write_text(
        '#!/bin/sh\nshift\n[ "$#" -eq 1 ] || exit 255\ntouch "$0.ran"\nexec sh -c "$1"\n',
        encoding="utf-8",
    )
    fake_ssh.chmod(0o755)
    read = transcript_run.read_remote(
        entry(config, (str(fake_ssh), "host-a")), options=lock_options(tmp_path)
    )
    assert read.gaps == [] and len(read.records) == 2
    assert Path(f"{fake_ssh}.ran").exists(), (
        "the read must go through the via, as ssh would carry it"
    )


HELLO = '{"kind": "hello", "protocol": 1}'
RECORD = (
    '{"kind": "record", "project": "p-0123456789ab", "session_id": "s1", "record": {}}'
)
END = '{"kind": "diag", "event": "end"}'


@pytest.mark.skipif(
    sys.platform == "win32", reason="the hostile host is a POSIX shell script"
)
@pytest.mark.parametrize(
    ("lines", "tail", "kept"),
    [
        ([HELLO, RECORD.replace('"s1"', '"../../outside"'), END], "", 0),
        ([HELLO, RECORD.replace('"p-0123456789ab"', '"../p"'), END], "", 0),
        ([HELLO, RECORD], '{"kind": "re', 1),
        (['{"kind": "hello", "protocol": 2}', END], "", 0),
        ([HELLO, '{"kind": "exec", "argv": ["rm"]}', END], "", 0),
        ([HELLO, RECORD], "", 1),
    ],
    ids=[
        "path-in-session-id",
        "path-in-project",
        "truncated",
        "other-protocol",
        "unknown-kind",
        "no-end-line",
    ],
)
def test_hostile_stream_is_a_protocol_gap(tmp_path, lines, tail, kept):
    host = tmp_path / "hostile-host"
    quoted = " ".join(f"'{line}'" for line in lines)
    host.write_text(
        f"#!/bin/sh\ncat >/dev/null\nprintf '%s\\n' {quoted}\nprintf '%s' '{tail}'\n",
        encoding="utf-8",
    )
    host.chmod(0o755)
    read = transcript_run.read_remote(entry(tmp_path, (str(host), "host-b")))
    assert [g.kind for g in read.gaps] == ["protocol"]
    assert len(read.records) == kept


@pytest.mark.skipif(
    not sys.platform.startswith("linux"),
    reason="the abstract-socket lock is Linux only",
)
def test_many_waiting_readers_each_get_busy_quickly(tmp_path):
    name = lock_options(tmp_path)["lock_name"]
    holder = transcript_run.local_lock(name)
    assert holder.acquired
    results: list = []

    def probe() -> None:
        started = time.monotonic()
        lock = transcript_run.local_lock(name)
        results.append((lock.acquired, lock.holder_pid, time.monotonic() - started))

    try:
        probes = [threading.Thread(target=probe) for _ in range(12)]
        for thread in probes:
            thread.start()
        for thread in probes:
            thread.join(timeout=10)
    finally:
        holder.release()
    assert len(results) == 12, "a probe hung on the holder's socket"
    assert not any(acquired for acquired, *_ in results)
    pids = {pid for _, pid, _ in results}
    assert pids <= {os.getpid(), None}, (
        "a probe that times out under load may report no holder, but any holder pid it reports must be ours"
    )
    assert os.getpid() in pids, "at least one probe must observe the holder pid"
    assert max(elapsed for *_, elapsed in results) < 5


def test_relock_after_release_in_one_process(tmp_path):
    name = lock_options(tmp_path)["lock_name"]
    first = transcript_run.local_lock(name)
    first.release()
    second = transcript_run.local_lock(name)
    second.release()
    assert (first.acquired, second.acquired) == (True, True), (
        "a released lock must be free for this process again"
    )


def test_local_readers_share_the_data_dir_lock_across_socket_names(host, tmp_path):
    config, _ = host
    data = data_dir(tmp_path)
    other_reader = transcript_run.data_dir_lock(
        str(Path(data) / transcript_run.DATA_LOCK_FILE)
    )
    assert other_reader.acquired
    try:
        read = transcript_run.read_remote(
            entry(config, None),
            data_dir=data,
            options={**lock_options(tmp_path), **NO_WAIT},
        )
    finally:
        other_reader.release()
    assert ([g.kind for g in read.gaps], read.records) == (["busy"], []), (
        "a reader the abstract socket cannot see is still found"
    )


def _unshare_net_works() -> bool:
    unshare = shutil.which("unshare")
    if unshare is None:
        return False
    return (
        subprocess.run(  # noqa: S603 -- test fixture checks resolved unshare binary
            [unshare, "-rn", "true"],
            capture_output=True,
            timeout=30,
        ).returncode
        == 0
    )


@pytest.mark.skipif(
    not _unshare_net_works(),
    reason="unshare -rn (a user and network namespace) is not available here",
)
def test_local_reader_in_another_network_namespace_sees_the_file_lock(host, tmp_path):
    config, _ = host
    data = data_dir(tmp_path)
    holder = transcript_run.data_dir_lock(
        str(Path(data) / transcript_run.DATA_LOCK_FILE)
    )
    assert holder.acquired
    args = {
        "config_dir": str(config),
        **lock_options(tmp_path),
        **NO_WAIT,
        "data_lock": str(Path(data) / transcript_run.DATA_LOCK_FILE),
    }
    try:
        done = subprocess.run(  # noqa: S603 -- test fixture runs trusted subprocess argv
            [
                shutil.which("unshare") or "unshare",
                "-rn",
                *transcript_run.command(None),
            ],
            input=transcript_run.manifest(args),
            capture_output=True,
            timeout=60,
        )
    finally:
        holder.release()
    gaps = [
        m["gap"]
        for m in map(json.loads, done.stdout.splitlines())
        if m["kind"] == "gap"
    ]
    assert gaps == ["busy"], done.stdout.decode("utf-8", "replace")


@pytest.mark.skipif(
    os.name != "posix" or os.geteuid() == 0,
    reason="needs POSIX permissions a non-root user cannot bypass",
)
def test_unwritable_data_dir_is_a_sandboxed_gap(host, tmp_path):
    config, _ = host
    data = Path(data_dir(tmp_path))
    data.chmod(0o500)
    try:
        read = transcript_run.read_remote(
            entry(config, None), data_dir=str(data), options=lock_options(tmp_path)
        )
        capped = transcript_run.read_remote(
            entry(config, None),
            data_dir=str(data),
            options={**lock_options(tmp_path), "capped": True},
        )
    finally:
        data.chmod(0o700)
    assert ([g.kind for g in read.gaps], read.records) == (["sandboxed"], [])
    assert (capped.gaps, len(capped.records)) == ([], 2), (
        "a capped lookup takes no lock, so it still reads"
    )


@pytest.mark.parametrize(
    "platform", [None, "darwin"], ids=["this-platform", "no-abstract-socket"]
)
def test_remote_read_writes_no_file(host, tmp_path, monkeypatch, platform):
    config, _ = host
    data = data_dir(tmp_path)
    tmpdir = tmp_path / "tmpdir"
    tmpdir.mkdir()
    monkeypatch.setenv("TMPDIR", str(tmpdir))
    options = {
        **lock_options(tmp_path),
        **({"lock_platform": platform} if platform else {}),
    }
    before = snapshot(tmp_path)
    read = transcript_run.read_remote(
        entry(config, SH_VIA), data_dir=data, options=options
    )
    assert read.gaps == [] and len(read.records) == 2
    assert snapshot(tmp_path) == before, (
        "a read over a via must create no lock file, in TMPDIR or anywhere else"
    )
    if platform:
        assert [d["mechanism"] for d in read.diags if d.get("event") == "lock"] == [
            "missing"
        ]


def test_checked_lock_name_bounds_the_name_below_the_socket_limit():
    assert transcript_run.checked_lock_name("a" * 80) == "a" * 80
    for bad in ("a" * 81, "bad/name", "", "-lead"):
        with pytest.raises(ValueError):
            transcript_run.checked_lock_name(bad)


def test_lock_refusal_words_a_held_and_a_timed_out_lock():
    held = transcript_run.HostLock("abstract-socket", False, 42)
    assert transcript_run.lock_refusal(held) == {
        "gap": "busy",
        "detail": "another reader holds the host lock by pid 42",
        "holder_pid": 42,
    }
    assert transcript_run.lock_refusal(held, waited_s=5) == {
        "gap": "lock_timeout",
        "detail": "another reader holds the host lock by pid 42, still after waiting 5 s",
        "holder_pid": 42,
    }
    sandboxed = transcript_run.HostLock(
        "data-dir-flock", False, gap="sandboxed", detail="read-only data dir"
    )
    assert transcript_run.lock_refusal(sandboxed) == {
        "gap": "sandboxed",
        "detail": "read-only data dir",
        "holder_pid": None,
    }
