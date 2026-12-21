# test-scope: plugins/planning/surface/schema/*.schema.json plugins/planning/.claude-plugin/plugin.json plugins/planning/shared/schema/*.schema.json plugins/planning/surface/question_shape.py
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


class TestLoad(unittest.TestCase):
    def test_twenty_people_writing_once_a_second(self):
        d = tmpdir(self)
        app = server.App(d, watch_tunnel=False)
        app.serve()
        self.addCleanup(app.shutdown)
        port = app.guest_port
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
        latencies, references, locals_, failures = [], [], [], []
        lock = threading.Lock()
        state_writes = []
        real_write = session.write_private

        def counted_write(path, text):
            if path == app.session.path:
                state_writes.append(len(text))
            real_write(path, text)

        def local_write(path, text):
            t = threading.Thread(target=detached.write_private, args=(path, text))
            t.start()
            t.join()

        def person(i):
            try:
                run(i)
            except Exception as e:
                failures.append(("person", i, repr(e)))
                joined.abort()

        def run(i):
            code, _, out = call(
                port,
                "POST",
                "/api/join",
                {
                    "name": f"Person {i}",
                    "device": "phone",
                    "key": app.session.state["session"]["guestKey"],
                },
                {"CF-Connecting-IP": f"198.51.100.{i}"},
            )
            joined.wait()
            if not go.wait(JOIN_TIMEOUT):
                raise TimeoutError("start signal never came")
            if code != 200:
                failures.append(("join", code, out))
                return
            me = {
                "X-Session-Secret": out["secret"],
                "CF-Connecting-IP": f"198.51.100.{i}",
            }
            reference = d / f"reference-{i}.json"
            end = time.monotonic() + seconds
            next_write = time.monotonic() + (i % 10) / 10
            next_poll = time.monotonic()
            n = 0
            while time.monotonic() < end:
                now = time.monotonic()
                if now >= next_poll:
                    call(port, "GET", "/api/state", headers=me)
                    next_poll += POLL_EVERY
                if now >= next_write:
                    n += 1
                    text = app.session.path.read_text(encoding="utf-8")
                    t0 = time.perf_counter()
                    call(port, "GET", "/branding.css")
                    t1 = time.perf_counter()
                    local_write(reference, text)
                    local = time.perf_counter() - t1
                    ref = time.perf_counter() - t0
                    t0 = time.perf_counter()
                    code, _, out = call(
                        port,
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
                    with lock:
                        if code == 200:
                            latencies.append(took)
                            references.append(ref)
                            locals_.append(local)
                        else:
                            failures.append(("answer", code, out))
                    next_write = time.monotonic() + WRITE_EVERY
                time.sleep(0.01)

        joined = threading.Barrier(PEOPLE + 1, timeout=JOIN_TIMEOUT)
        go = threading.Event()
        threads = [
            threading.Thread(target=person, args=(i,), daemon=True)
            for i in range(1, PEOPLE + 1)
        ]
        for t in threads:
            t.start()
        try:
            joined.wait()
        except threading.BrokenBarrierError:
            self.fail(f"not every person joined: {failures}")
        with mock.patch.object(session, "write_private", counted_write):
            go.set()
            for t in threads:
                t.join(seconds + 60)
        self.assertEqual([t.name for t in threads if t.is_alive()], [])
        self.assertEqual(failures, [])
        p95 = statistics.quantiles(latencies, n=20)[-1]
        ref95 = statistics.quantiles(references, n=20)[-1]
        local95 = statistics.quantiles(locals_, n=20)[-1]
        print(
            f"\nload: {PEOPLE} people, {len(latencies)} writes in {seconds:.0f} s, p50 {statistics.median(latencies) * 1000:.1f} ms, p95 {p95 * 1000:.1f} ms; "
            f"reference p95 {ref95 * 1000:.1f} ms (local {local95 * 1000:.1f} ms), ratio {p95 / ref95:.1f}"
        )
        self.assertEqual(
            len(state_writes),
            len(latencies),
            "each answer writes the state once and each poll writes nothing",
        )
        self.assertGreaterEqual(
            len(latencies), PEOPLE * int(seconds / (WRITE_EVERY + p95 + ref95)) * 0.9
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
