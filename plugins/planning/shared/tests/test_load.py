# test-scope: plugins/planning/surface/schema/*.schema.json plugins/planning/.claude-plugin/plugin.json plugins/planning/shared/schema/event.schema.json plugins/planning/shared/schema/question-shape.schema.json plugins/planning/surface/question_shape.py
"""20 people writing once a second each, while each page polls /api/state every 1.5 s.

The figure in README.md "Load" comes from this test: it prints the p95 write latency. Its bounds
are relative, so a slow or contended host moves both sides: every answer is timed next to a
reference from the same thread (an HTTP round trip that takes no lock, then a durable write of the
same state on the same disk), and the answer p95 must stay within REFERENCE_RATIO of the reference
p95. Each answer must also cost exactly one durable write of the state, and polls none.
SHARED_LOAD_SECONDS sets the run (default 10).
"""

from __future__ import annotations

import os
import statistics
import threading
import time
import unittest
from unittest import mock

from support import call, tmpdir

import detached
import server
import session

PEOPLE = 20
WRITE_EVERY = 1.05
POLL_EVERY = 1.5
REFERENCE_RATIO = 5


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
        latencies, references, failures, lock = [], [], [], threading.Lock()
        state_writes = []
        real_write = session.write_private

        def counted_write(path, text):
            if path == app.session.path:
                state_writes.append(len(text))
            real_write(path, text)

        def person(i):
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
            go.wait()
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
                    detached.write_private(reference, text)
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
                        else:
                            failures.append(("answer", code, out))
                    next_write = time.monotonic() + WRITE_EVERY
                time.sleep(0.01)

        joined, go = threading.Barrier(PEOPLE + 1), threading.Event()
        threads = [
            threading.Thread(target=person, args=(i,)) for i in range(1, PEOPLE + 1)
        ]
        for t in threads:
            t.start()
        joined.wait()
        with mock.patch.object(session, "write_private", counted_write):
            go.set()
            for t in threads:
                t.join(seconds + 60)
        self.assertEqual(failures, [])
        p95 = statistics.quantiles(latencies, n=20)[-1]
        ref95 = statistics.quantiles(references, n=20)[-1]
        print(
            f"\nload: {PEOPLE} people, {len(latencies)} writes in {seconds:.0f} s, p50 {statistics.median(latencies) * 1000:.1f} ms, p95 {p95 * 1000:.1f} ms; "
            f"reference p95 {ref95 * 1000:.1f} ms, ratio {p95 / ref95:.1f}"
        )
        self.assertEqual(
            len(state_writes),
            len(latencies),
            "each answer writes the state once and each poll writes nothing",
        )
        self.assertGreaterEqual(
            len(latencies), PEOPLE * int(seconds / (WRITE_EVERY + p95)) * 0.9
        )
        self.assertLess(
            p95,
            REFERENCE_RATIO * ref95,
            f"answer p95 is over {REFERENCE_RATIO}x the reference p95",
        )


if __name__ == "__main__":
    unittest.main()
