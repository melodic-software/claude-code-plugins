from __future__ import annotations

import os
import sys
import threading

import pytest
import transcript_limits


@pytest.mark.skipif(
    not sys.platform.startswith("linux"), reason="Linux abstract AF_UNIX sockets only"
)
def test_holder_pid_retries_when_abstract_socket_backlog_is_full(tmp_path, monkeypatch):
    monkeypatch.setattr(transcript_limits, "LOCK_BACKLOG", 1)
    name = f"audit-sessions-backlog-{os.getpid()}-{id(tmp_path)}"
    holder = transcript_limits.local_lock(name)
    assert holder.acquired
    barrier = threading.Barrier(12)
    results: list[tuple[bool, int | None]] = []

    def probe() -> None:
        barrier.wait()
        lock = transcript_limits.local_lock(name)
        results.append((lock.acquired, lock.holder_pid))

    try:
        probes = [threading.Thread(target=probe) for _ in range(12)]
        for thread in probes:
            thread.start()
        for thread in probes:
            thread.join(timeout=10)
    finally:
        holder.release()
    assert len(results) == 12
    assert set(results) == {(False, os.getpid())}
