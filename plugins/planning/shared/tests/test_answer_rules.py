# test-scope: plugins/planning/shared/session.py plugins/planning/shared/session_lib/*.py plugins/planning/shared/server.py plugins/planning/shared/schema/*.schema.json
# test-scope: plugins/planning/shared/tests/test_session.py plugins/planning/shared/tests/test_server.py plugins/planning/shared/tests/support.py plugins/planning/surface/question_shape.py plugins/planning/surface/schema.py
# test-scope: plugins/planning/.claude-plugin/plugin.json plugins/planning/surface/schema/*.schema.json plugins/planning/lib/branding_helper.py plugins/planning/lib/config-cascade.mjs plugins/planning/lib/view-registry.mjs plugins/planning/lib/view-settings.mjs plugins/planning/lib/yaml-subset.mjs
# test-scope: plugins/planning/shared/cfdns.py plugins/planning/shared/claude_config_dir.py plugins/planning/shared/detached.py plugins/planning/shared/liveserve.py plugins/planning/shared/session_bridge.py plugins/planning/shared/share.py plugins/planning/shared/share_summary.py plugins/planning/shared/tunnel.py
# test-scope: plugins/planning/shared/web/*.js plugins/planning/shared/web/*.css plugins/planning/shared/web/index.html plugins/planning/shared/web/proto.html
"""Answer throttling by route, reactions of removed people, and a watcher key used on another route."""

from __future__ import annotations

from typing import Any

import test_server
import test_session as ts

cases: Any = ts


class TestAnswerRules(ts.SessionCase):
    def setUp(self) -> None:
        super().setUp()
        case: Any = self
        self.ann, self.bo, self.cy = case.people("Ann", "Bo", "Cy")

    def test_each_answer_route_is_throttled_under_its_own_name(self) -> None:
        case: Any = self
        case.open_round(cases.text_q("Q1"), cases.choice_q("Q2"), cases.text_q("Q3"))
        case.act("lock", ts.HOST, {"qid": "Q3", "card": "c:rec"})
        for method, body in (
            ("pick", {"qid": "Q2", "option": "opt-1", "view": "focus"}),
            ("suggest", {"qid": "Q3", "text": "Change it"}),
            ("request_merge", {"to": case.bo}),
            ("comment", {"qid": "Q1", "text": "One"}),
        ):
            with self.subTest(method=method):
                case.act(method, case.ann, body)
                with self.assertRaises(ts.session.DomainError) as ctx:
                    getattr(case.s, method)(case.ann, body)
                err: Any = ctx.exception
                self.assertEqual(err.code, "slow-down")

    def test_a_removed_persons_reaction_on_a_comment_is_not_shown(self) -> None:
        case: Any = self
        case.open_round(cases.text_q("Q1"))
        cid = case.act("comment", case.ann, {"qid": "Q1", "text": "One"})["id"]
        for pid in (case.bo, case.cy):
            case.act(
                "react_comment",
                pid,
                {"qid": "Q1", "id": cid, "emoji": "👍", "on": True},
            )

        def shown() -> Any:
            (c,) = case.s.snapshot(ts.HOST)["discussions"]["Q1"]
            return c.get("reactions")

        self.assertEqual(shown(), {"👍": [case.bo, case.cy]})
        case.act("set_removed", ts.HOST, {"pid": case.bo, "on": True})
        self.assertEqual(shown(), {"👍": [case.cy]})
        case.act("set_removed", ts.HOST, {"pid": case.cy, "on": True})
        self.assertIsNone(shown())


class TestMisplacedWatcherKey(test_server.ServerCase):
    def test_a_misplaced_watcher_key_gets_one_answer_before_any_route_check(
        self,
    ) -> None:
        case: Any = self
        case.open_round("Q1")
        _, ann = case.join("Ann")
        code, _, out = case.post("/api/watcher", {}, ann)
        self.assertEqual(code, 200, out)
        key = {"X-Watcher-Key": out["token"]}
        for code, _, out in (
            case.get("/api/state", key),
            case.get("/nope", key),
            case.post("/api/chat", {"text": "hi"}, key),
            case.post("/nope", {}, key),
        ):
            self.assertEqual(
                (code, out["error"], out["message"]),
                (
                    401,
                    "unknown-session",
                    "A watcher key works only on /api/mine/requests.",
                ),
            )
