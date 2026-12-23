# test-scope: plugins/planning/surface/schema/*.schema.json plugins/planning/.claude-plugin/plugin.json plugins/planning/shared/schema/*.schema.json plugins/planning/surface/question_shape.py
# test-scope: plugins/planning/lib/config-cascade.mjs plugins/planning/lib/view-registry.mjs plugins/planning/lib/view-settings.mjs plugins/planning/lib/yaml-subset.mjs
"""20 people writing once a second each, while each page polls /api/state every 1.5 s.

The figure in README.md "Load" comes from this test: it prints the p95 write latency. Its bounds
are: the answer p95 stays within REFERENCE_RATIO of the p95 of a reference timed beside each answer
from the same thread (an HTTP round trip that takes no lock, then a durable write of the same state
on the same disk, run on a fresh thread), and under P95_CEILING unless the reference's local part,
which runs no server code, shows the host stalled past STALL. Each answer must also cost exactly
one durable write of the state, and polls none. SHARED_LOAD_SECONDS sets the run (default 10).
"""

from __future__ import annotations

import os
import statistics
import sys
import threading
import time
import unittest
from pathlib import Path
from typing import Any
from unittest import mock

_SHARED = str(Path(__file__).resolve().parents[1])
if _SHARED not in sys.path:
    sys.path.insert(0, _SHARED)

import detached  # noqa: E402
import server  # noqa: E402
import session  # noqa: E402
from support import call, tmpdir  # noqa: E402

PEOPLE = 20
WRITE_EVERY = 1.05
POLL_EVERY = 1.5
REFERENCE_RATIO = 5
P95_CEILING = 1.0
STALL = 0.1
JOIN_TIMEOUT = 30


def _local_write(path: Path, text: str) -> None:
    t = threading.Thread(target=detached.write_private, args=(path, text))
    t.start()
    t.join()


class _LoadRunner:
    def __init__(self, app: Any, d: Path, seconds: float) -> None:
        self.app: Any = app
        self.d: Path = d
        self.port: int = app.guest_port
        self.seconds: float = seconds
        self.latencies: list[float] = []
        self.references: list[float] = []
        self.locals_: list[float] = []
        self.failures: list[tuple[Any, ...]] = []
        self.lock = threading.Lock()
        self.joined = threading.Barrier(PEOPLE + 1, timeout=JOIN_TIMEOUT)
        self.go = threading.Event()

    def _run_write_cycle(
        self, i: int, n: int, me: dict[str, str], reference: Path
    ) -> None:
        text = self.app.session.path.read_text(encoding="utf-8")
        t0 = time.perf_counter()
        call(self.port, "GET", "/branding.css")
        t1 = time.perf_counter()
        _local_write(reference, text)
        local = time.perf_counter() - t1
        ref = time.perf_counter() - t0
        t0 = time.perf_counter()
        code, _, out = call(
            self.port,
            "POST",
            "/api/answer",
            {
                "qid": "Q1",
                "text": f"Answer {n} from {i}",
                "device": "phone",
                "view": "focus",
            },
            me,
        )
        took = time.perf_counter() - t0
        with self.lock:
            if code == 200:
                self.latencies.append(took)
                self.references.append(ref)
                self.locals_.append(local)
            else:
                self.failures.append(("answer", code, out))

    def run_person(self, i: int) -> None:
        try:
            self._run(i)
        except Exception as e:
            self.failures.append(("person", i, repr(e)))
            self.joined.abort()

    def _run(self, i: int) -> None:
        code, _, out = call(
            self.port,
            "POST",
            "/api/join",
            {
                "name": f"Person {i}",
                "device": "phone",
                "key": self.app.session.state["session"]["guestKey"],
            },
            {"CF-Connecting-IP": f"198.51.100.{i}"},
        )
        self.joined.wait()
        if not self.go.wait(JOIN_TIMEOUT):
            raise TimeoutError("start signal never came")
        if code != 200:
            self.failures.append(("join", code, out))
            return
        me = {
            "X-Session-Secret": out["secret"],
            "CF-Connecting-IP": f"198.51.100.{i}",
        }
        reference = self.d / f"reference-{i}.json"
        end = time.monotonic() + self.seconds
        next_write = time.monotonic() + (i % 10) / 10
        next_poll = time.monotonic()
        n = 0
        while time.monotonic() < end:
            now = time.monotonic()
            if now >= next_poll:
                call(self.port, "GET", "/api/state", headers=me)
                next_poll += POLL_EVERY
            if now >= next_write:
                n += 1
                self._run_write_cycle(i, n, me, reference)
                next_write = time.monotonic() + WRITE_EVERY
            time.sleep(0.01)


class TestLoad(unittest.TestCase):
    def test_twenty_people_writing_once_a_second(self):
        d = tmpdir(self)
        app = server.App(d, watch_tunnel=False)
        app.serve()
        self.addCleanup(app.shutdown)
        q = {
            "id": "Q1",
            "text": "Which payment step?",
            "alternatives": [],
            "dependsOn": [],
            "purpose": "decide",
            "format": {"kind": "text"},
        }
        app.session.apply({"ops": [{"op": "open-round", "questions": [q]}]})
        seconds = float(os.environ.get("SHARED_LOAD_SECONDS") or 10)
        runner = _LoadRunner(app, d, seconds)
        state_writes = []
        real_write = session.write_private

        def counted_write(path, text):
            if path == app.session.path:
                state_writes.append(len(text))
            real_write(path, text)

        threads = [
            threading.Thread(target=runner.run_person, args=(i,), daemon=True)
            for i in range(1, PEOPLE + 1)
        ]
        for t in threads:
            t.start()
        try:
            runner.joined.wait()
        except threading.BrokenBarrierError:
            self.fail(f"not every person joined: {runner.failures}")
        with mock.patch.object(session, "write_private", counted_write):
            runner.go.set()
            for t in threads:
                t.join(seconds + 60)
        self.assertEqual([t.name for t in threads if t.is_alive()], [])
        self.assertEqual(runner.failures, [])
        p95 = statistics.quantiles(runner.latencies, n=20)[-1]
        ref95 = statistics.quantiles(runner.references, n=20)[-1]
        local95 = statistics.quantiles(runner.locals_, n=20)[-1]
        print(
            f"\nload: {PEOPLE} people, {len(runner.latencies)} writes in {seconds:.0f} s, p50 {statistics.median(runner.latencies) * 1000:.1f} ms, p95 {p95 * 1000:.1f} ms; "
            f"reference p95 {ref95 * 1000:.1f} ms (local {local95 * 1000:.1f} ms), ratio {p95 / ref95:.1f}"
        )
        self.assertEqual(
            len(state_writes),
            len(runner.latencies),
            "each answer writes the state once and each poll writes nothing",
        )
        self.assertGreaterEqual(
            len(runner.latencies),
            PEOPLE * int(seconds / (WRITE_EVERY + p95 + ref95)) * 0.9,
        )
        self.assertLess(
            p95,
            REFERENCE_RATIO * ref95,
            f"answer p95 is over {REFERENCE_RATIO}x the reference p95",
        )
        self.assertLess(
            p95,
            P95_CEILING if local95 < STALL else float("inf"),
            f"answer p95 is over {P95_CEILING} s while the host was not stalled",
        )


if __name__ == "__main__":
    unittest.main()
