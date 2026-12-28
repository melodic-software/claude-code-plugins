# test-scope: plugins/planning/surface/schema/*.schema.json plugins/planning/.claude-plugin/plugin.json plugins/planning/shared/schema/*.schema.json plugins/planning/surface/question_shape.py plugins/planning/surface/schema.py automation.json lib/claude_config_dir.py
# test-scope: plugins/planning/lib/config-cascade.mjs plugins/planning/lib/view-registry.mjs plugins/planning/lib/view-settings.mjs plugins/planning/lib/yaml-subset.mjs
from __future__ import annotations

import sys
import threading
import unittest
from pathlib import Path
from typing import Any
from unittest import mock

if (_SHARED := str(Path(__file__).resolve().parents[1])) not in sys.path:
    sys.path.insert(0, _SHARED)

import server
import session
from support import call, tmpdir

PEOPLE = 20
POLLS_EACH = 4
JOIN_TIMEOUT = 30
FINISH_TIMEOUT = 120


class _LoadRunner:
    def __init__(self, app: Any) -> None:
        self.app: Any = app
        self.port: int = app.guest_port
        self.failures: list[tuple[Any, ...]] = []
        self.joined = threading.Barrier(PEOPLE + 1, timeout=JOIN_TIMEOUT)
        self.go = threading.Event()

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
        for _ in range(POLLS_EACH):
            code, _, out = call(self.port, "GET", "/api/state", headers=me)
            if code != 200:
                self.failures.append(("poll", code, out))
        code, _, out = call(
            self.port,
            "POST",
            "/api/answer",
            {
                "qid": "Q1",
                "text": f"Answer from {i}",
                "device": "phone",
                "view": "focus",
            },
            me,
        )
        if code != 200:
            self.failures.append(("answer", code, out))


class TestLoad(unittest.TestCase):
    def test_twenty_people_answering_at_once_cost_one_state_write_each(self):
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
        runner = _LoadRunner(app)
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
                t.join(FINISH_TIMEOUT)
        self.assertEqual([t.name for t in threads if t.is_alive()], [])
        self.assertEqual(runner.failures, [])
        self.assertEqual(
            len(state_writes),
            PEOPLE,
            "each answer writes the state once and each poll writes nothing",
        )


if __name__ == "__main__":
    unittest.main()
