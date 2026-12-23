# test-scope: plugins/planning/surface/tests/fixtures/ledger-legacy/*
# test-scope: plugins/planning/scripts/testdata/interview-ledger-glossary.md
# test-scope: plugins/planning/surface/schema/*.schema.json plugins/planning/.claude-plugin/plugin.json
# test-scope: lib/org-standards.sh lib/org-standards-checkout.sh docs/conventions/source-control.yaml plugins/planning/shared/schema/*.schema.json plugins/planning/scripts/check-open-questions.sh plugins/planning/scripts/lib/check-sweep.sh

from __future__ import annotations

import base64
import html.parser
import json
import os
import random
import re
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from typing import Any, ClassVar

HERE = Path(__file__).resolve().parent
if str(HERE) not in sys.path:
    sys.path.insert(0, str(HERE))

import exporters  # noqa: E402
from interview_server import rebuild_responses  # noqa: E402

ROUND = HERE / "round.py"
CHECK = HERE.parent / "scripts" / "check-open-questions.sh"
SESSION_LEDGER = HERE.parent / "scripts" / "testdata" / "interview-ledger-glossary.md"
REPO = HERE.parents[2]
BASH = shutil.which("bash")
MARKDOWNLINT = shutil.which(
    str(REPO / "node_modules" / ".bin" / "markdownlint-cli2")
) or shutil.which("markdownlint-cli2")
AT = "2026-09-24T10:00:00Z"


def question(qid, **extra):
    q = {
        "id": qid,
        "short": f"Short {qid}",
        "title": f"Question {qid}?",
        "recommendation": f"Recommended answer for {qid}.",
        "commits": [],
        "alternatives": [
            {"key": "a", "text": f"Alt a of {qid}"},
            {"key": "b", "text": "Later"},
        ],
        "round": 1,
        "history": [{"at": AT, "by": "claude", "text": "Asked."}],
    }
    q.update(extra)
    return q


def event(seq, qid, kind, alt=None, text=""):
    return {"seq": seq, "id": qid, "kind": kind, "alt": alt, "text": text, "at": AT}


RESTATED = {
    "goal": "Ship the build cache.\n- Finish line: merged — checked by ci-status via the pull request's checks",
    "acceptance": "- builds reuse the cache",
}


def confirmed(events, **sections):
    """(events plus a Confirm of rev 1, [rev 1]); rev 1 holds RESTATED and sections."""
    seq = max([e["seq"] for e in events] or [0]) + 1
    confirm = {**event(seq, None, "confirm-understanding", "confirm"), "contentRev": 1}
    rev = {"rev": 1, "at": AT, "sections": {**RESTATED, **sections}}
    return [*events, confirm], [rev]


class SessionCase(unittest.TestCase):
    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp(prefix="iv-export-"))
        self.addCleanup(shutil.rmtree, self.tmp, ignore_errors=True)
        self.dir = self.tmp / "data"
        self.dir.mkdir()

    def session(
        self, questions, events, meta=None, restatement=None, restatements=None
    ):
        doc = {
            "meta": meta or {"title": "Export test", "eyebrow": "surface eyebrow text"},
            "rev": 1,
            "groups": [],
            "questions": questions,
            "visuals": [],
        }
        if restatements:
            doc["restatements"] = restatements
            doc["restatement"] = restatements[-1]
        if restatement:
            doc["restatement"] = restatement
        (self.dir / "questions.json").write_text(json.dumps(doc), encoding="utf-8")
        responses, history = rebuild_responses(events)
        (self.dir / "responses.json").write_text(
            json.dumps(
                {
                    "seq": max([e["seq"] for e in events] or [0]),
                    "events": events,
                    "responses": responses,
                    "history": history,
                }
            ),
            encoding="utf-8",
        )

    def rp(self, *args, d=None):
        p = subprocess.run(  # noqa: S603  # trusted local script via sys.executable
            [sys.executable, str(ROUND), "--dir", str(d or self.dir), *args],
            capture_output=True,
            text=True,
            timeout=60,
        )
        return p.returncode, p.stdout + p.stderr

    def export(self, what, d=None):
        out = self.tmp / f"{what}-{len(list(self.tmp.iterdir()))}.out"
        rc, text = self.rp(f"export-{what}", "--out", str(out), d=d)
        self.assertEqual(rc, 0, text)
        return out

    def check(self, *args):
        self.assertIsNotNone(BASH, "bash not on PATH")
        p = subprocess.run(  # noqa: S603  # trusted bash executable resolved via shutil.which
            [BASH, str(CHECK), *[str(a) for a in args]],
            capture_output=True,
            text=True,
            timeout=60,
        )
        return p.returncode, p.stdout + p.stderr

    def decided(self):
        """Q1 accepted with both commitments confirmed, Q2 alt, Q3 own, Q4 archived."""
        qs = [
            question("Q1", commits=["One writer only", "No network"]),
            question("Q2"),
            question("Q3"),
            question("Q4", archived={"why": "Off the chosen path.", "at": AT}),
        ]
        events = [
            event(1, "Q1", "accept"),
            event(2, "Q1", "confirm", alt="0"),
            event(3, "Q2", "alt", alt="a", text="with a note"),
            event(4, "Q3", "own", text="My own words."),
            event(5, "Q1", "confirm", alt="1"),
        ]
        self.session(qs, events)


def with_records(path):
    """The ledger at `path` with the glossary-lookup and ADR-outcome records the procedure
    check needs under --brief appended."""
    with Path(path).open("a", encoding="utf-8") as f:
        f.write(
            "\n## Glossary lookup\n\noff (domain_docs)\n\n## ADR outcomes\n\n"
            "- every other decision | declined: easy to reverse\n"
        )
    return path


def register_rows(path):
    text = Path(path).read_text(encoding="utf-8")
    return [line for line in text.splitlines() if re.match(r"^- Q\d+ \|", line)]


class TestExportLedger(SessionCase):
    """AC27."""

    def test_decided_session_passes_the_gate(self):
        self.decided()
        ledger = self.export("ledger")
        rc, out = self.check("--ledger", ledger)
        self.assertEqual(rc, 0, out + ledger.read_text(encoding="utf-8"))
        self.assertIn("status=clean", out)

    def test_one_open_question_exits_1(self):
        self.decided()
        doc = json.loads((self.dir / "questions.json").read_text(encoding="utf-8"))
        doc["questions"].append(question("Q5"))
        (self.dir / "questions.json").write_text(json.dumps(doc), encoding="utf-8")
        rc, out = self.check("--ledger", self.export("ledger"))
        self.assertEqual(rc, 1, out)

    def test_row_shapes_and_status_mapping(self):
        self.decided()
        text = self.export("ledger").read_text(encoding="utf-8")
        self.assertEqual(text.count("## Open-question register"), 1)
        rows = register_rows(self.export("ledger"))
        self.assertEqual(len(rows), 4)
        self.assertRegex(
            rows[0],
            r"^- Q1 \| answered \| round 1 \| Question Q1\? \| answer:: accepted: ",
        )
        self.assertIn("commitments:: +One writer only; +No network", rows[0])
        self.assertIn("alt a: Alt a of Q2", rows[1])
        self.assertIn("free-text: My own words.", rows[2])
        self.assertRegex(rows[3], r"^- Q4 \| withdrawn \| .*Off the chosen path\.")
        self.assertIn("**Decision tree:**", text)
        self.assertLess(
            text.index("**Decision tree:**"), text.index("## Open-question register")
        )
        self.assertIn("### Deferred questions", text)
        self.assertNotIn("surface eyebrow text", text)

    def test_a_waiting_question_stays_open_even_with_a_decision(self):
        qs = [
            question(
                "Q1", waiting=True, waitingBy="user", waitsOn="your confirmation of X"
            ),
            question("Q2", waiting=True, waitsOn="research"),
        ]
        self.session(qs, [event(1, "Q1", "own", text="Yes if X holds.")])
        rows = register_rows(self.export("ledger"))
        self.assertRegex(
            rows[0], r"^- Q1 \| open \| .*hold:: user your confirmation of X"
        )
        self.assertRegex(rows[1], r"^- Q2 \| open \| .*hold:: claude research")

    def test_a_decision_set_aside_by_a_user_hold_does_not_count(self):
        later = "2026-09-24T10:00:05Z"
        qs = [
            question("Q1", setAsideAt=AT),
            question("Q2", setAsideAt=AT),
            question(
                "Q3",
                setAsideAt=AT,
                terminal={
                    "decision": "accept",
                    "alt": None,
                    "text": "",
                    "updatedAt": AT,
                },
            ),
        ]
        newer = dict(event(2, "Q2", "accept"), at=later)
        self.session(qs, [event(1, "Q1", "own", text="If X?"), newer])
        rows = register_rows(self.export("ledger"))
        self.assertRegex(rows[0], r"^- Q1 \| open \|")
        self.assertRegex(rows[1], r"^- Q2 \| answered \| .*accepted: ")
        self.assertRegex(rows[2], r"^- Q3 \| open \|")

    def test_a_page_decision_is_set_aside_by_seq_and_a_terminal_one_by_time(self):
        q = {"id": "Q1", "setAsideAt": AT, "setAsideSeq": 3}
        page = {"decision": "accept", "updatedAt": AT, "seq": 4}
        self.assertIs(exporters.latest_decision(q, {"Q1": page}), page)
        self.assertIsNone(exporters.latest_decision(q, {"Q1": {**page, "seq": 3}}))
        term = {"decision": "accept", "updatedAt": AT}
        self.assertIsNone(exporters.latest_decision({**q, "terminal": term}, {}))

    def test_a_terminal_decision_with_a_rev_is_set_aside_by_rev(self):
        q = {"id": "Q1", "setAsideAt": AT, "setAsideRev": 5}
        term = {"decision": "accept", "updatedAt": AT, "rev": 6}
        self.assertIs(exporters.latest_decision({**q, "terminal": term}, {}), term)
        held = {**term, "rev": 5}
        self.assertIsNone(exporters.latest_decision({**q, "terminal": held}, {}))

    def test_non_contiguous_ids_are_never_renumbered(self):
        self.session(
            [question("J2"), question("J1"), question("Q7")],
            [
                event(1, "J1", "accept"),
                event(2, "J2", "accept"),
                event(3, "Q7", "accept"),
            ],
        )
        ledger = self.export("ledger")
        rows = register_rows(ledger)
        self.assertEqual([r.split(" | ")[0] for r in rows], ["- Q7", "- Q8", "- Q9"])
        self.assertNotIn("[Q7]", rows[0])
        self.assertIn("[J1]", rows[1])
        self.assertIn("[J2]", rows[2])
        self.assertIn(
            "- gap | Q1-Q6 | never assigned\n", ledger.read_text(encoding="utf-8")
        )
        rc, out = self.check("--ledger", ledger)
        self.assertEqual(rc, 0, out)

    def test_numbering_keeps_ledger_numbers_and_numbers_only_new_ids(self):
        self.assertEqual(
            exporters.numbering(["J1", "Q7"], {"Q7": 1, "J1": 2}), {"Q7": 1, "J1": 2}
        )
        self.assertEqual(
            exporters.numbering(["Q1", "Q2", "Q600"]),
            {"Q1": 1, "Q2": 2, "Q600": 600},
        )
        self.assertEqual(
            exporters.numbering(
                ["Q1", "Q2", "Q3", "Q4", "J1"], {"Q1": 1, "Q2": 2, "Q3": 3}
            ),
            {"Q1": 1, "Q2": 2, "Q3": 3, "Q4": 4, "J1": 5},
        )
        self.assertEqual(
            exporters.numbering(["J1", "Q3"], {"J1": 3}), {"J1": 3, "Q3": 4}
        )

    RENUMBERED = (
        "# Interview ledger\n\n## Open-question register\n\n"
        "- Q1 | answered | round 1 | Question Q7? | [Q7] free-text: first\n"
        "- Q2 | answered | round 1 | Question J1? | [J1] free-text: second\n"
    )

    def test_a_renumbered_ledger_exports_twice_with_the_numbers_it_holds(self):
        self.session([question("J1"), question("Q7")], [])
        text = self.RENUMBERED
        for export in ("first", "second"):
            _, rows, _ = exporters.merged_register(self.dir, text)
            self.assertEqual(
                [(r["n"], r["id"]) for r in rows],
                [("Q1", "Q7"), ("Q2", "J1")],
                f"{export} export",
            )
            self.assertTrue(rows[0]["resolution"].startswith("[Q7]"), rows[0])
            self.assertTrue(rows[1]["resolution"].startswith("[J1]"), rows[1])
            text = exporters.export_ledger(self.dir, text)

    def test_an_imported_renumbered_ledger_exports_alone_with_the_numbers_it_held(self):
        seed = self.tmp / "seed.md"
        seed.write_text(
            "# Interview ledger\n\n## Open-question register\n\n"
            "- Q1 | answered | round 1 | Question J1? | [J1] free-text: legacy\n"
            "- Q2 | answered | round 1 | Question Q1? | [Q1] free-text: page\n",
            encoding="utf-8",
        )
        fresh = self.tmp / "fresh"
        fresh.mkdir()
        rc, out = self.rp("import-ledger", "--ledger", str(seed), d=fresh)
        self.assertEqual(rc, 0, out)
        rows = register_rows(self.export("ledger", d=fresh))
        self.assertEqual(
            [r.split(" | ")[0] + " " + r.split(" | ")[4][:4] for r in rows],
            ["- Q1 [J1]", "- Q2 [Q1]"],
            "an export with no --ledger renumbered the imported rows",
        )
        rc, out = self.rp("validate", d=fresh)
        self.assertEqual(rc, 0, out)

    def test_export_ledger_keeps_each_hand_written_gap_line_in_place(self):
        self.session([question("Q1"), question("Q5"), question("Q9")], [])
        ledger = self.tmp / "ledger.md"
        ledger.write_text(
            "# Interview ledger\n\n## Open-question register\n\n"
            "- Q1 | open | round 1 | Question Q1? |\n"
            "- gap | Q2-Q4 | dropped before the page\n"
            "- Q5 | open | round 1 | Question Q5? |\n"
            "- gap | Q6-Q8 | the shared session's ids ran ahead\n"
            "- Q9 | open | round 1 | Question Q9? |\n",
            encoding="utf-8",
            newline="\n",
        )
        out = self.tmp / "exported.md"
        rc, text = self.rp("export-ledger", "--ledger", str(ledger), "--out", str(out))
        self.assertEqual(rc, 0, text)
        register = out.read_text(encoding="utf-8").split("## Open-question register")[1]
        lines = [x for x in register.splitlines() if x.startswith("- ")]
        self.assertEqual(
            [x.split(" | ")[:2] for x in lines[:5]],
            [
                ["- Q1", "open"],
                ["- gap", "Q2-Q4"],
                ["- Q5", "open"],
                ["- gap", "Q6-Q8"],
                ["- Q9", "open"],
            ],
        )
        self.assertIn("- gap | Q6-Q8 | the shared session's ids ran ahead", lines)
        rc, verdict = self.check("--ledger", out)
        self.assertEqual(rc, 1, verdict)
        self.assertIn("registered=3 open=3", verdict)

    GAPPED = (
        "# Interview ledger\n\n## Open-question register\n\n"
        "- Q1 | open | round 1 | Question Q1? |\n"
        "- gap | Q2-Q9 | the shared session's ids ran ahead\n"
    )

    def test_a_new_id_never_lands_in_a_declared_gap(self):
        self.session([question("Q1"), question("J1")], [])
        _, rows, _ = exporters.merged_register(self.dir, self.GAPPED)
        self.assertEqual(
            [(r["n"], r["id"]) for r in rows], [("Q1", "Q1"), ("Q10", "J1")]
        )
        self.assertTrue(rows[1]["resolution"].startswith("[J1]"), rows[1])
        self.assertEqual(
            exporters.numbering(["Q1", "J1"], {"Q1": 1}, [(2, 9)]), {"Q1": 1, "J1": 10}
        )

    def test_a_page_q_id_inside_a_declared_gap_is_numbered_after_it(self):
        self.session([question("Q1"), question("Q5")], [])
        _, rows, _ = exporters.merged_register(self.dir, self.GAPPED)
        self.assertEqual(
            [(r["n"], r["id"]) for r in rows], [("Q1", "Q1"), ("Q10", "Q5")]
        )
        self.assertTrue(rows[1]["resolution"].startswith("[Q5]"), rows[1])

    def test_export_ledger_keeps_a_gap_line_past_the_last_row_and_the_gate_accepts_it(
        self,
    ):
        self.session([question("Q1"), question("Q2")], [])
        ledger = self.tmp / "ledger.md"
        ledger.write_text(
            "# Interview ledger\n\n## Open-question register\n\n"
            "- Q1 | open | round 1 | Question Q1? |\n"
            "- Q2 | open | round 1 | Question Q2? |\n"
            "- gap | Q3-Q5 | ids a peer session holds\n",
            encoding="utf-8",
            newline="\n",
        )
        out = self.tmp / "exported.md"
        rc, text = self.rp("export-ledger", "--ledger", str(ledger), "--out", str(out))
        self.assertEqual(rc, 0, text)
        register = out.read_text(encoding="utf-8").split("## Open-question register")[1]
        lines = [x for x in register.split("###")[0].splitlines() if x.startswith("- ")]
        self.assertEqual(lines[-1], "- gap | Q3-Q5 | ids a peer session holds")
        self.assertEqual([x.split(" | ")[0] for x in lines], ["- Q1", "- Q2", "- gap"])
        rc, verdict = self.check("--ledger", out)
        self.assertEqual(rc, 1, verdict)
        self.assertIn("registered=2 open=2", verdict)

    def test_sync_ledger_places_each_gap_line_by_its_range(self):
        self.session([question("Q1"), question("Q5"), question("Q6")], [])
        ledger = self.tmp / "ledger.md"
        ledger.write_text(
            "# Interview ledger\n\n## Open-question register\n\n"
            "- Q1 | open | round 1 | Question Q1? |\n"
            "- gap | Q2-Q4 | dropped before the page\n"
            "- Q5 | open | round 1 | Question Q5? |\n\n"
            "## Notes\n\nkept as written\n",
            encoding="utf-8",
            newline="\n",
        )
        rc, text = self.rp("sync-ledger", "--ledger", str(ledger))
        self.assertEqual(rc, 0, text)
        synced = ledger.read_text(encoding="utf-8")
        register = synced.split("## Open-question register")[1].split("## Notes")[0]
        lines = [x for x in register.splitlines() if x.startswith("- ")]
        self.assertEqual(
            [x.split(" | ")[0] for x in lines], ["- Q1", "- gap", "- Q5", "- Q6"]
        )
        self.assertIn("- gap | Q2-Q4 | dropped before the page", lines)
        self.assertTrue(synced.endswith("## Notes\n\nkept as written\n"), synced)
        rc, verdict = self.check("--ledger", ledger)
        self.assertEqual(rc, 1, verdict)

    MALFORMED_GAP = (
        "# Interview ledger\n\n## Open-question register\n\n"
        "- Q1 | open | round 1 | Question Q1? |\n"
        "- gap | Q2 | no range\n"
        "- Q5 | open | round 1 | Question Q5? |\n"
    )

    def malformed_gap_ledger(self):
        self.session([question("Q1"), question("Q5")], [])
        ledger = self.tmp / "ledger.md"
        ledger.write_bytes(self.MALFORMED_GAP.encode("utf-8"))
        return ledger

    def test_export_ledger_refuses_a_malformed_gap_line(self):
        ledger = self.malformed_gap_ledger()
        out = self.tmp / "exported.md"
        rc, text = self.rp("export-ledger", "--ledger", str(ledger), "--out", str(out))
        self.assertNotEqual(rc, 0, text)
        self.assertIn("refused: malformed gap line '- gap | Q2 | no range'", text)
        self.assertFalse(out.exists())

    def test_sync_ledger_refuses_a_malformed_gap_line(self):
        ledger = self.malformed_gap_ledger()
        rc, text = self.rp("sync-ledger", "--ledger", str(ledger))
        self.assertNotEqual(rc, 0, text)
        self.assertIn("refused: malformed gap line '- gap | Q2 | no range'", text)
        self.assertEqual(ledger.read_bytes(), self.MALFORMED_GAP.encode("utf-8"))

    GATE_GAP_LINES: ClassVar[dict[str, tuple[int, int] | None]] = {
        "- gap | Q2-Q4 | the shared session's ids ran ahead": (2, 4),
        "- gap | Q2-Q3 | dropped before the page": (2, 3),
        "- gap | Q2-Q2 | an example": (2, 2),
        "- gap | Q2 | no range": None,
        "- gap | Q3-Q2 | reversed": None,
        "- gap | Q2-Q2 |": None,
        "- gap | Q02-Q3 | a leading zero": None,
    }

    def test_the_gap_line_grammar_matches_the_gate(self):
        for line, ends in self.GATE_GAP_LINES.items():
            with self.subTest(line=line):
                self.assertEqual(exporters.parse_gap(line), ends)
                ledger = self.tmp / "gate-gap.md"
                ledger.write_text(
                    "# Interview ledger\n\n## Open-question register\n\n"
                    "- Q1 | answered | round 1 | One? | yes\n"
                    f"{line}\n"
                    "- Q5 | answered | round 1 | Five? | yes\n",
                    encoding="utf-8",
                    newline="\n",
                )
                _, verdict = self.check("--ledger", ledger)
                self.assertEqual("malformed gap line" in verdict, ends is None, verdict)
        self.assertIsNone(exporters.parse_gap("- gap, see below"))

    def test_a_q_id_new_to_the_ledger_keeps_its_number(self):
        self.session([question("Q1"), question("Q2"), question("Q600")], [])
        _, rows, _ = exporters.merged_register(
            self.dir,
            "# Interview ledger\n\n## Open-question register\n\n"
            "- Q1 | open | round 1 | Question Q1? |\n"
            "- Q2 | open | round 1 | Question Q2? |\n",
        )
        self.assertEqual([r["n"] for r in rows], ["Q1", "Q2", "Q600"])
        self.assertFalse([r for r in rows if r["resolution"].startswith("[")])

    def test_a_new_q_id_whose_number_the_ledger_holds_takes_the_next_number(self):
        self.session([question("Q1"), question("J1"), question("Q2")], [])
        _, rows, _ = exporters.merged_register(
            self.dir,
            "# Interview ledger\n\n## Open-question register\n\n"
            "- Q1 | open | round 1 | Question Q1? |\n"
            "- Q2 | open | round 1 | Question J1? | [J1]\n",
        )
        self.assertEqual(
            [(r["n"], r["id"]) for r in rows],
            [("Q1", "Q1"), ("Q2", "J1"), ("Q3", "Q2")],
        )
        self.assertTrue(rows[2]["resolution"].startswith("[Q2]"), rows[2])

    def test_numbering_keeps_every_q_id_and_numbers_others_after_the_highest(self):
        self.assertEqual(
            exporters.numbering(["Q500", "Q1", "Q2", "Q501"]),
            {"Q1": 1, "Q2": 2, "Q500": 500, "Q501": 501},
        )
        self.assertEqual(
            exporters.numbering(["Q2", "Q1", "Q3"]), {"Q1": 1, "Q2": 2, "Q3": 3}
        )
        self.assertEqual(exporters.numbering(["Q7", "J1"]), {"Q7": 7, "J1": 8})

    def test_gapped_q_ids_keep_their_number_with_no_lead(self):
        self.session(
            [question(i) for i in ("Q1", "Q2", "Q500")],
            [event(1, "Q500", "accept")],
        )
        ledger = self.tmp / "ledger.md"
        ledger.write_text(
            "# Interview ledger\n\n## Open-question register\n\n"
            "- Q1 | open | round 1 | Question Q1? |\n"
            "- Q2 | open | round 1 | Question Q2? |\n"
            "- Q300 | answered | round 1 | Ledger only? | free-text: kept\n"
            "- Q500 | open | round 1 | Question Q500? |\n",
            encoding="utf-8",
        )
        _, rows, _ = exporters.merged_register(
            self.dir, ledger.read_text(encoding="utf-8")
        )
        self.assertEqual([r["n"] for r in rows], ["Q1", "Q2", "Q300", "Q500"])
        self.assertEqual([r["id"] for r in rows], ["Q1", "Q2", "Q300", "Q500"])
        self.assertFalse([r for r in rows if r["resolution"].startswith("[")])

    def test_pipes_and_newlines_in_text_do_not_break_rows(self):
        self.session(
            [question("Q1", title="A | B\n## heading?")],
            [event(1, "Q1", "own", text="line one\n```\nline | two")],
        )
        ledger = self.export("ledger")
        rc, out = self.check("--ledger", ledger)
        self.assertEqual(rc, 0, out + ledger.read_text(encoding="utf-8"))


class TestExportBrief(SessionCase):
    """AC28 and the Brief's sections."""

    def deferred_session(self, restated=False):
        qs = [
            question("Q1", commits=["Unticked promise"]),
            question("Q2"),
            question("Q3"),
        ]
        events = [
            event(1, "Q1", "own", text="Mine."),
            event(2, "Q2", "defer", text="after the pilot"),
            event(3, "Q3", "accept"),
        ]
        if restated:
            events, revs = confirmed(events)
            self.session(qs, events, restatements=revs)
        else:
            self.session(qs, events)

    def test_deferred_questions_pass_the_brief_cross_check(self):
        self.deferred_session(restated=True)
        ledger, brief = self.export("ledger"), self.export("brief")
        rc, out = self.check("--ledger", ledger, "--brief", brief)
        self.assertEqual(rc, 0, out + brief.read_text(encoding="utf-8"))
        self.assertIn("brief=ok", out)

    def test_an_unrestated_export_is_stamped_and_fails_the_gate(self):
        self.deferred_session()
        ledger, brief = self.export("ledger"), self.export("brief")
        text = brief.read_text(encoding="utf-8")
        tldr = text.split("### TLDR")[1].split("###")[0]
        self.assertIn("- Restatement: UNCONFIRMED (no restatement posted)\n", tldr)
        self.assertIn("- Page title: Export test\n", tldr)
        rc, out = self.check("--ledger", ledger, "--brief", brief)
        self.assertEqual(rc, 1, out + text)
        self.assertIn("brief=unconfirmed status=incomplete", out)
        self.assertIn("UNCONFIRMED (no restatement posted)", out)

    def test_a_source_quote_in_facts_stays_out_of_the_brief_and_report(self):
        quote = "Exact words the decision rests on."
        self.session(
            [
                question(
                    "Q1", facts=f"> {quote}\n\n[section](https://example.com/doc#s)"
                )
            ],
            [event(1, "Q1", "accept")],
        )
        for what in ("brief", "report"):
            text = self.export(what).read_text(encoding="utf-8")
            self.assertNotIn(quote, text, what)

    def test_brief_shape(self):
        self.deferred_session()
        text = self.export("brief").read_text(encoding="utf-8")
        headings = [line for line in text.splitlines() if line.startswith("#")]
        self.assertEqual(
            headings,
            [
                "## Brief",
                "### TLDR",
                "### Problem",
                "### Intent",
                "### Goal",
                "### Work size",
                "### Constraints",
                "### Acceptance criteria",
                "### Captured assumptions",
                "### Out-of-scope",
                "### Deferred questions",
                "## Plan",
            ],
        )
        self.assertIn("Export test", text)
        self.assertNotIn("Unticked promise", text)
        self.assertRegex(text, r"- Q2: .*\*\*arbiter: USER-RESERVED\*\*")
        self.assertTrue(text.rstrip().endswith("## Plan"))
        self.assertNotIn("superseded-by-plan", text)
        self.assertIn(
            "### Problem\n\n- Gap: unknown\n- Who / how many: unknown\n- Frequency: unknown\n"
            "- Trend: unknown\n- Cost: unknown\n- Evidence: unknown\n\n### Intent",
            text,
        )
        self.assertIn(
            "### Work size\n\n- Appetite: not assessed\n- Size: not assessed\n"
            "- Uncertainty: not assessed\n- Split signals: not assessed\n\n### Constraints",
            text,
        )

    def test_exported_brief_passes_the_procedure_heading_check(self):
        self.deferred_session(restated=True)
        rc, out = self.check(
            "--ledger",
            with_records(self.export("ledger")),
            "--brief",
            self.export("brief"),
            "--procedure",
        )
        self.assertNotIn("Brief is missing the section", out)
        self.assertIn("procedure=ok", out)
        self.assertEqual(rc, 0, out)

    PLAN_HEAD = "# Plan: export test\n\nNotes above the Brief stay as written.\n\n"
    STALE = "## Brief\n\n### TLDR\n\n- a stale hand-merged Brief\n\n"
    PLAN_TAIL = (
        "## Plan\n\n1. First step.\n\n"
        "```markdown\n## Brief\n\nA fenced heading is not the Brief.\n```\n"
    )

    def merged_plan(self, text):
        """(ledger, PLAN.md) after `export-brief --ledger --into` ran on a PLAN.md holding text."""
        self.deferred_session(restated=True)
        ledger = self.export("ledger")
        plan = self.tmp / "PLAN.md"
        plan.write_bytes(text.encode("utf-8"))
        rc, out = self.rp("export-brief", "--ledger", str(ledger), "--into", str(plan))
        self.assertEqual(rc, 0, out)
        return ledger, plan

    def brief_section(self, ledger, nl="\n"):
        """The `## Brief` section of the --out export, as --into writes it before a heading."""
        out = self.tmp / "brief-section.md"
        rc, text = self.rp("export-brief", "--ledger", str(ledger), "--out", str(out))
        self.assertEqual(rc, 0, text)
        full = out.read_text(encoding="utf-8")
        brief = full[: full.rindex("\n## Plan\n")].rstrip("\n")
        self.assertTrue(brief.startswith("## Brief\n"), brief)
        return brief.replace("\n", nl) + nl + nl

    def test_into_replaces_the_brief_section_and_keeps_every_other_byte(self):
        ledger, plan = self.merged_plan(self.PLAN_HEAD + self.STALE + self.PLAN_TAIL)
        merged = plan.read_bytes().decode("utf-8")
        self.assertNotIn("stale hand-merged", merged)
        self.assertEqual(
            merged, self.PLAN_HEAD + self.brief_section(ledger) + self.PLAN_TAIL
        )
        rc, out = self.check(
            "--ledger", with_records(ledger), "--brief", plan, "--procedure"
        )
        self.assertEqual(rc, 0, out)
        self.assertIn("brief=ok", out)

    def test_into_keeps_a_crlf_file_crlf(self):
        head, stale, tail = (
            x.replace("\n", "\r\n")
            for x in (self.PLAN_HEAD, self.STALE, self.PLAN_TAIL)
        )
        ledger, plan = self.merged_plan(head + stale + tail)
        self.assertEqual(
            plan.read_bytes().decode("utf-8"),
            head + self.brief_section(ledger, "\r\n") + tail,
        )

    def test_into_a_brief_at_the_end_of_the_file_ends_with_one_newline(self):
        ledger, plan = self.merged_plan(self.PLAN_HEAD + self.STALE)
        self.assertEqual(
            plan.read_bytes().decode("utf-8"),
            self.PLAN_HEAD + self.brief_section(ledger)[:-1],
        )

    def test_into_keeps_a_scope_change_note_above_the_first_subheading(self):
        heading = "## Brief\n\n"
        note = "> 2026-10-25 scope change: started fresh because the goal moved.\n\n"
        stale = heading + note + self.STALE[len(heading) :]
        ledger, plan = self.merged_plan(self.PLAN_HEAD + stale + self.PLAN_TAIL)
        fresh = self.brief_section(ledger)
        self.assertEqual(
            plan.read_bytes().decode("utf-8"),
            self.PLAN_HEAD + heading + note + fresh[len(heading) :] + self.PLAN_TAIL,
        )

    def test_into_reads_fences_as_the_gate_does(self):
        nested = (
            "## Brief\n\n### TLDR\n\n````markdown\n```\n## Plan\n```\n~~~\n````\n\n"
        )
        ledger, plan = self.merged_plan(self.PLAN_HEAD + nested + self.PLAN_TAIL)
        self.assertEqual(
            plan.read_bytes().decode("utf-8"),
            self.PLAN_HEAD + self.brief_section(ledger) + self.PLAN_TAIL,
        )

    def test_into_refuses_a_plan_with_no_brief_heading_or_two(self):
        self.deferred_session()
        plan = self.tmp / "PLAN.md"
        for text, why in (
            (self.PLAN_HEAD + self.PLAN_TAIL, "no `## Brief` heading"),
            (
                self.PLAN_HEAD + self.STALE + self.STALE + self.PLAN_TAIL,
                "2 `## Brief` headings",
            ),
            (
                self.PLAN_HEAD
                + "## Brief\n\n```\nnever closed\n\n## Plan\n\n1. First step.\n",
                "a fenced block that never closes",
            ),
        ):
            with self.subTest(why=why):
                plan.write_bytes(text.encode("utf-8"))
                rc, out = self.rp("export-brief", "--into", str(plan))
                self.assertEqual(rc, 1, out)
                self.assertIn(why, out)
                self.assertNotIn("Traceback", out)
                self.assertEqual(plan.read_bytes().decode("utf-8"), text)

    def test_into_a_missing_file_writes_the_whole_export(self):
        self.deferred_session()
        plan = self.tmp / "new" / "PLAN.md"
        rc, out = self.rp("export-brief", "--into", str(plan))
        self.assertEqual(rc, 0, out)
        self.assertEqual(
            plan.read_text(encoding="utf-8"),
            self.export("brief").read_text(encoding="utf-8"),
        )

    def test_merged_plan_passes_markdownlint(self):
        if not MARKDOWNLINT:
            self.skipTest(
                "markdownlint-cli2 not installed; `npm ci` at the repository root"
            )
        _, plan = self.merged_plan(self.PLAN_HEAD + self.STALE + self.PLAN_TAIL)
        bash_exe = BASH or "bash"
        org = subprocess.run(  # noqa: S603  # trusted bash executable resolved via shutil.which
            [
                bash_exe,
                str(REPO / "lib" / "org-standards.sh"),
                "dir",
                "--root",
                str(REPO),
            ],
            capture_output=True,
            text=True,
            timeout=120,
        )
        config = Path(org.stdout.strip()) / ".markdownlint-cli2.jsonc"
        if (org.returncode != 0 or not config.is_file()) and (
            os.environ.get("CI") or os.environ.get("STANDARDS_DIR")
        ):
            self.fail(
                "the standards org layer's .markdownlint-cli2.jsonc could not be read, and CI or STANDARDS_DIR says it must be"
            )
        if org.returncode != 0 or not config.is_file():
            self.skipTest(
                "the standards org layer's .markdownlint-cli2.jsonc could not be read"
            )
        shutil.copy(config, self.tmp)
        p = subprocess.run(  # noqa: S603  # trusted markdownlint executable resolved via shutil.which
            [MARKDOWNLINT, plan.name],
            cwd=self.tmp,
            capture_output=True,
            text=True,
            timeout=120,
        )
        self.assertEqual(p.returncode, 0, p.stdout + p.stderr)

    def acceptance_section(self, acceptance, verdicts=("confirm",)):
        self.session(
            [question("Q1")],
            [event(1, "Q1", "accept")]
            + [
                {**event(2 + i, None, "confirm-understanding", alt), "contentRev": 1}
                for i, alt in enumerate(verdicts)
            ],
            restatement={
                "rev": 1,
                "at": AT,
                "sections": {"goal": RESTATED["goal"], "acceptance": acceptance},
            },
        )
        text = self.export("brief").read_text(encoding="utf-8")
        return text, text.split("### Acceptance criteria")[1].split("###")[0]

    def test_restated_acceptance_criteria_become_plain_bullets(self):
        text, section = self.acceptance_section(
            "- AC one is testable\n\n- [ ] AC two\n[x] AC three"
        )
        self.assertEqual(
            [x for x in section.splitlines() if x],
            ["- AC one is testable", "- AC two", "- AC three"],
        )
        self.assertNotIn("none recorded in the interview surface", text)

    def test_unconfirmed_or_rejected_restatement_exports_no_criteria(self):
        for verdicts in ((), ("off",), ("confirm", "off")):
            with self.subTest(verdicts=verdicts):
                text, section = self.acceptance_section("- AC one", verdicts)
                self.assertNotIn("AC one", text)
                self.assertIn("- none recorded in the interview surface", section)

    def test_later_confirm_after_off_exports_criteria(self):
        _, section = self.acceptance_section("- AC one", ("off", "confirm"))
        self.assertIn("- AC one", section)

    def test_no_restatement_keeps_the_none_line(self):
        self.deferred_session()
        text = self.export("brief").read_text(encoding="utf-8")
        self.assertIn("- none recorded in the interview surface", text)

    def test_restated_acceptance_cannot_add_a_heading_or_fence(self):
        text, section = self.acceptance_section("# Sneaky\n```\n~~~")
        headings = [x for x in text.splitlines() if x.startswith("#")]
        self.assertEqual(
            headings[:8],
            [
                "## Brief",
                "### TLDR",
                "### Problem",
                "### Intent",
                "### Goal",
                "### Work size",
                "### Constraints",
                "### Acceptance criteria",
            ],
        )
        self.assertNotIn("# Sneaky", headings)
        self.assertFalse(
            any(x.startswith(("- `", "- ~")) for x in section.splitlines())
        )
        rc, out = self.check(
            "--ledger", self.export("ledger"), "--brief", self.export("brief")
        )
        self.assertEqual(rc, 0, out)
        self.assertIn("brief=ok", out)

    def test_confirmed_commitment_stays_on_its_decision_and_archived_is_out_of_scope(
        self,
    ):
        self.decided()
        text = self.export("brief").read_text(encoding="utf-8")
        assumptions = text.split("### Captured assumptions")[1].split("###")[0]
        self.assertEqual(assumptions.strip(), "- none")
        constraints = text.split("### Constraints")[1].split("###")[0]
        self.assertIn("confirmed: One writer only; No network", constraints)
        scope = text.split("### Out-of-scope")[1].split("###")[0]
        self.assertIn("Off the chosen path.", scope)

    COVERAGE = (
        "Are the criteria missing an unwanted-behavior case and a state-driven case?"
    )

    SECOND = "Which reader is the report for?"

    def ask(self, at):
        """A second Notes line from Claude that needs an answer, posted at `at`."""
        return {"at": at, "by": "claude", "text": self.SECOND, "needsAnswer": True}

    def with_coverage_prompt(self, events, *asks):
        """Q1 accepted, then the coverage prompt posted in Notes with needsAnswer, then any
        further asks, then events."""
        self.session([question("Q1")], [event(1, "Q1", "accept"), *events])
        path = self.dir / "questions.json"
        doc = json.loads(path.read_text(encoding="utf-8"))
        doc["notes"] = [
            {
                "at": "2026-09-24T10:05:00Z",
                "by": "claude",
                "text": self.COVERAGE,
                "needsAnswer": True,
            },
            *asks,
        ]
        path.write_text(json.dumps(doc), encoding="utf-8")
        text = self.export("brief").read_text(encoding="utf-8")
        return text.split("### Captured assumptions")[1].split("###")[0]

    def test_an_unanswered_notes_ask_is_reported_under_captured_assumptions(self):
        before = {
            **event(2, None, "note", text="An earlier note."),
            "at": "2026-09-24T10:01:00Z",
        }
        assumptions = self.with_coverage_prompt([before])
        self.assertIn(f"- asked in Notes, not answered: {self.COVERAGE}\n", assumptions)

    def test_an_answered_notes_ask_is_not_reported(self):
        reply = {
            **event(2, None, "note", text="Neither applies."),
            "at": "2026-09-24T10:06:00Z",
        }
        assumptions = self.with_coverage_prompt([reply])
        self.assertNotIn("asked in Notes", assumptions)

    def test_one_reply_answers_only_the_oldest_of_two_asks(self):
        second = self.ask("2026-09-24T10:05:00Z")
        reply = {
            **event(2, None, "note", text="Neither applies."),
            "at": "2026-09-24T10:06:00Z",
        }
        assumptions = self.with_coverage_prompt([reply], second)
        self.assertNotIn(self.COVERAGE, assumptions)
        self.assertIn(f"- asked in Notes, not answered: {self.SECOND}\n", assumptions)

    def test_a_reply_before_an_ask_does_not_answer_it(self):
        later = self.ask("2026-09-24T10:07:00Z")
        reply = {
            **event(2, None, "note", text="Neither applies."),
            "at": "2026-09-24T10:06:00Z",
        }
        assumptions = self.with_coverage_prompt([reply], later)
        self.assertNotIn(self.COVERAGE, assumptions)
        self.assertIn(f"- asked in Notes, not answered: {self.SECOND}\n", assumptions)


LEDGER_HEAD = "# Interview ledger\n\n## Open-question register\n\n"


class TestBriefIds(SessionCase):
    """The Brief numbers questions as the ledger does and carries the ledger's own rows."""

    def gapped(self):
        """Page ids Q1, Q2 and Q5; the ledger also holds Q3 and Q4, deferred there only."""
        events, revs = confirmed(
            [
                event(1, "Q1", "accept"),
                event(2, "Q2", "alt", alt="a"),
                event(3, "Q5", "defer", text="the pilot"),
            ]
        )
        self.session(
            [question("Q1"), question("Q2"), question("Q5")], events, restatements=revs
        )
        ledger = self.tmp / "hand-ledger.md"
        ledger.write_text(
            LEDGER_HEAD + "- Q1 | answered | round 1 | Question Q1? | accepted\n"
            "- Q2 | answered | round 1 | Question Q2? | a\n"
            "- Q3 | deferred | round 1 | Four unclaimed? | deferred to planning\n"
            "- Q4 | deferred | round 1 | Which cap? | USER-RESERVED until the pilot\n"
            "- Q5 | deferred | round 1 | Question Q5? | the pilot\n",
            encoding="utf-8",
        )
        return ledger

    def brief_with(self, ledger):
        out = self.tmp / "brief-with.md"
        rc, text = self.rp("export-brief", "--out", str(out), "--ledger", str(ledger))
        self.assertEqual(rc, 0, text)
        return out.read_text(encoding="utf-8")

    def test_ledger_only_deferred_rows_reach_the_brief_under_their_real_ids(self):
        ledger = self.gapped()
        text = self.brief_with(ledger)
        deferred = text.split("### Deferred questions")[1].split("##")[0]
        self.assertRegex(
            deferred,
            r"- Q3: Four unclaimed\?, defer until deferred to planning; \*\*arbiter: /planning:plan\*\*",
        )
        self.assertRegex(
            deferred,
            r"- Q4: Which cap\?, defer until USER-RESERVED until the pilot; \*\*arbiter: USER-RESERVED\*\*",
        )
        self.assertRegex(deferred, r"- Q5: Question Q5\?, defer until the pilot;")
        self.assertIn("- 5 questions: 2 answered, 3 deferred", text)
        self.assertNotIn("[Q", text)
        brief = self.tmp / "brief-with.md"
        rc, out = self.check("--ledger", ledger, "--brief", brief)
        self.assertEqual(rc, 0, out)
        self.assertIn("brief=ok", out)

    def test_a_single_question_brief_tldr_reads_question_in_the_singular(self):
        ledger = self.tmp / "one-ledger.md"
        ledger.write_text(
            LEDGER_HEAD + "- Q1 | answered | round 1 | Question Q1? | accepted\n",
            encoding="utf-8",
        )
        text = self.brief_with(ledger)
        self.assertIn("- 1 question: 1 answered", text)
        self.assertNotIn("1 questions", text)

    def test_a_ledger_only_named_field_deferral_reads_unescaped_in_defer_until(self):
        ledger = self.gapped()
        text = ledger.read_text(encoding="utf-8")
        text = text.replace(
            "deferred to planning", "answer:: deferred: after a\\;b", 1
        ).replace(
            "USER-RESERVED until the pilot",
            "answer:: deferred; note:: wait for x\\;y",
            1,
        )
        ledger.write_text(text, encoding="utf-8")
        deferred = self.brief_with(ledger).split("### Deferred questions")[1]
        self.assertIn("- Q3: Four unclaimed?, defer until after a;b;", deferred)
        self.assertIn("- Q4: Which cap?, defer until wait for x;y;", deferred)
        self.assertNotIn("\\;", deferred)

    def test_constraint_lines_carry_the_real_id_not_a_position(self):
        text = self.brief_with(self.gapped())
        constraints = text.split("### Constraints")[1].split("###")[0]
        self.assertIn("- Q2 Short Q2: alt a:", constraints)
        self.assertNotIn("Q3 Short Q2", constraints)

    def constraint_ledger(self):
        ledger = self.tmp / "constraint-ledger.md"
        ledger.write_text(
            "## Constraint ledger\n\n"
            "- C1 | confirmed | internal tool only | user, round 1\n"
            "- C2 | inherited | floor scanners run a browser | PRD Assumptions\n"
            "```\n- C9 | confirmed | fenced, not a row\n```\n\n"
            "## Open-question register\n\n"
            "- Q1 | open | round 1 | Question Q1? | \n",
            encoding="utf-8",
        )
        return ledger

    def test_the_ledger_constraint_section_fills_constraints_without_a_restatement(
        self,
    ):
        self.session([question("Q1")], [])
        text = self.brief_with(self.constraint_ledger())
        constraints = text.split("### Constraints")[1].split("###")[0]
        self.assertIn(
            "- C1 (confirmed): internal tool only (user, round 1)", constraints
        )
        self.assertIn(
            "- C2 (inherited): floor scanners run a browser (PRD Assumptions)",
            constraints,
        )
        self.assertNotIn("C9", constraints)
        self.assertNotIn("none recorded", constraints)

    def test_a_confirmed_restatement_outranks_the_ledger_constraint_section(self):
        rev = {
            "rev": 1,
            "at": AT,
            "sections": {"constraints": "- stdlib only"},
        }
        self.session(
            [question("Q1")],
            [
                {
                    **event(1, None, "confirm-understanding", "confirm"),
                    "contentRev": 1,
                }
            ],
            restatements=[rev],
        )
        text = self.brief_with(self.constraint_ledger())
        constraints = text.split("### Constraints")[1].split("###")[0]
        self.assertIn("- stdlib only", constraints)
        self.assertNotIn("C1", constraints)

    def test_the_page_constraints_lead_and_the_ledger_adds_only_other_ids(self):
        self.session([question("Q1")], [])
        path = self.dir / "questions.json"
        doc = json.loads(path.read_text(encoding="utf-8"))
        doc["constraints"] = [{"id": "C1", "text": "Page wording.", "at": AT}]
        path.write_text(json.dumps(doc), encoding="utf-8")
        text = self.brief_with(self.constraint_ledger())
        constraints = text.split("### Constraints")[1].split("###")[0]
        self.assertIn("- C1: Page wording.", constraints)
        self.assertNotIn("internal tool only", constraints)
        self.assertIn("- C2 (inherited):", constraints)

    def test_without_a_ledger_a_gap_keeps_every_id_with_no_lead(self):
        events, revs = confirmed(
            [
                event(1, "Q1", "accept"),
                event(2, "Q3", "defer", text="later"),
                event(3, "Q4", "accept"),
            ]
        )
        self.session(
            [question("Q1"), question("Q3"), question("Q4")], events, restatements=revs
        )
        text = self.export("brief").read_text(encoding="utf-8")
        self.assertIn("- Q3: Question Q3?, defer until later;", text)
        self.assertIn("- Q4 Short Q4: accepted:", text)
        self.assertNotIn("[Q3]", text)
        self.assertNotIn("[Q4]", text)
        ledger = self.export("ledger")
        brief = self.export("brief")
        self.assertIn(
            "- gap | Q2-Q2 | never assigned\n", ledger.read_text(encoding="utf-8")
        )
        rc, out = self.check("--ledger", ledger, "--brief", brief)
        self.assertEqual(rc, 0, out)
        declared = ledger.read_text(encoding="utf-8").replace(
            "\n- Q3 |", "\n- gap | Q2-Q2 | dropped before the page\n- Q3 |", 1
        )
        ledger.write_text(declared, encoding="utf-8", newline="\n")
        rc, out = self.check("--ledger", ledger, "--brief", brief)
        self.assertEqual(rc, 0, out)
        self.assertIn("brief=ok", out)


class TestBriefRestatements(SessionCase):
    """Every restated section comes from the newest confirmed rev."""

    def rev(self, n, **sections):
        return {"rev": n, "at": f"2026-09-24T10:0{n}:00Z", "sections": sections}

    def confirm(self, seq, rev, alt="confirm"):
        return {
            **event(seq, None, "confirm-understanding", alt),
            "contentRev": rev,
            "at": f"2026-09-24T11:0{seq}:00Z",
        }

    def brief(self, restatements, verdicts):
        self.session(
            [question("Q1", archived={"why": "Dropped.", "at": AT}), question("Q2")],
            [event(1, "Q2", "accept"), *verdicts],
            restatements=restatements,
        )
        return self.export("brief").read_text(encoding="utf-8")

    def section(self, text, name):
        section = text.split(f"### {name}")[1].split("###")[0].split("\n## ")[0]
        return section.strip().splitlines()

    def test_a_confirmed_rev_one_survives_an_unconfirmed_rev_three(self):
        text = self.brief(
            [
                self.rev(
                    1,
                    goal="Cut p75 load time.",
                    constraints="- stdlib only",
                    acceptance="- p75 is 2.0 s or less\n- no new dependency",
                    outOfScope="- mobile layouts",
                ),
                self.rev(2, goal="Draft two.", acceptance="- narrowed"),
                self.rev(3, goal="Draft three.", acceptance="- narrower"),
            ],
            [self.confirm(2, 1)],
        )
        self.assertIn(
            "- Restatement: UNCONFIRMED (latest rev 3); the sections below are from confirmed rev 1",
            text,
        )
        self.assertEqual(
            self.section(text, "Goal"),
            ["Cut p75 load time.", "", "- Finish line: not settled yet"],
        )
        self.assertEqual(
            self.section(text, "Acceptance criteria"),
            ["- p75 is 2.0 s or less", "- no new dependency"],
        )
        self.assertEqual(self.section(text, "Constraints")[0], "- stdlib only")
        self.assertEqual(self.section(text, "Out-of-scope")[0], "- mobile layouts")
        self.assertIn("Dropped.", "\n".join(self.section(text, "Out-of-scope")))
        self.assertNotIn("Draft", text)

    def test_a_confirmed_latest_rev_is_stamped_with_its_time(self):
        text = self.brief(
            [self.rev(1, goal="One."), self.rev(2, goal="Two.")],
            [self.confirm(2, 2)],
        )
        self.assertIn("- Restatement: confirmed at rev 2, 2026-09-24T11:02:00Z", text)
        self.assertNotIn("UNCONFIRMED", text)
        self.assertEqual(
            self.section(text, "Goal"), ["Two.", "", "- Finish line: not settled yet"]
        )

    def test_no_rev_confirmed_is_stamped_unconfirmed_and_keeps_the_title_goal(self):
        text = self.brief(
            [self.rev(1, goal="One.", acceptance="- a")], [self.confirm(2, 1, "off")]
        )
        self.assertIn(
            "- Restatement: UNCONFIRMED (latest rev 1); no rev was confirmed", text
        )
        self.assertEqual(
            self.section(text, "Goal"),
            ["Export test", "", "- Finish line: not settled yet"],
        )
        self.assertIn("- none recorded in the interview surface", text)

    def test_a_withdrawn_confirm_does_not_count(self):
        text = self.brief(
            [self.rev(1, goal="One.")],
            [{**self.confirm(2, 1), "withdrawn": True}],
        )
        self.assertIn("UNCONFIRMED (latest rev 1)", text)

    def test_a_file_with_only_a_restatement_is_still_read(self):
        self.session(
            [question("Q1")],
            [event(1, "Q1", "accept"), self.confirm(2, 1)],
            restatement=self.rev(1, goal="Legacy goal."),
        )
        text = self.export("brief").read_text(encoding="utf-8")
        self.assertIn("- Restatement: confirmed at rev 1,", text)
        self.assertEqual(
            self.section(text, "Goal"),
            ["Legacy goal.", "", "- Finish line: not settled yet"],
        )

    def test_restated_problem_and_work_size_fill_their_sections(self):
        text = self.brief(
            [
                self.rev(
                    1,
                    problem="- Gap: builds lose their cache\n- Evidence: observed",
                    workSize="- Size: Small",
                )
            ],
            [self.confirm(2, 1)],
        )
        self.assertEqual(
            self.section(text, "Problem"),
            ["- Gap: builds lose their cache", "- Evidence: observed"],
        )
        self.assertEqual(self.section(text, "Work size"), ["- Size: Small"])

    def test_restated_tldr_leads_the_tldr_ahead_of_the_counts(self):
        tldr = ["- Ships the build cache", "- Leaves remote caching out"]
        text = self.brief(
            [
                self.rev(
                    1, goal="Ship it.", acceptance="- it ships", tldr="\n".join(tldr)
                )
            ],
            [self.confirm(2, 1)],
        )
        lines = self.section(text, "TLDR")
        self.assertEqual(lines[:2], tldr)
        self.assertTrue(lines[2].startswith("- 2 questions:"), lines)
        rc, out = self.check(
            "--ledger", self.export("ledger"), "--brief", self.export("brief")
        )
        self.assertEqual(rc, 0, out)
        self.assertIn("brief=ok", out)

    def test_every_restatement_section_reaches_the_brief(self):
        schema = json.loads(
            (HERE / "schema" / "questions.schema.json").read_text(encoding="utf-8")
        )
        keys = sorted(schema["$defs"]["sections"]["properties"])
        self.assertEqual(len(keys), 12, keys)
        text = self.brief(
            [self.rev(1, **{k: f"- marker {k} text" for k in keys})],
            [self.confirm(2, 1)],
        )
        for k in keys:
            with self.subTest(section=k):
                self.assertIn(f"marker {k} text", text)

    def test_restated_deferred_planning_owned_and_decisions_reach_the_brief(self):
        deferred = ["Q3: moderation model, defer until after V1", "offline mode"]
        owned = ["cache key layout", "Q4: retry budget"]
        decisions = ["Q2 answered: Question Q2? (accepted)", "Withdrawn (1): Q1"]
        text = self.brief(
            [
                self.rev(
                    1,
                    goal="Ship it.",
                    acceptance="- it ships",
                    deferred="\n".join(f"- {x}" for x in deferred),
                    planningOwned="\n".join(f"- {x}" for x in owned),
                    decisions="\n".join(decisions),
                )
            ],
            [self.confirm(2, 1)],
        )
        self.assertEqual(
            self.section(text, "Deferred questions"),
            [f"- {x}; **arbiter: /planning:plan**" for x in deferred + owned],
        )
        self.assertEqual(self.section(text, "Decisions"), [f"- {x}" for x in decisions])
        self.assertNotIn("- none", self.section(text, "Deferred questions"))
        rc, out = self.check(
            "--ledger", self.export("ledger"), "--brief", self.export("brief")
        )
        self.assertEqual(rc, 0, out)

    def test_restated_adr_verdicts_get_their_own_section_before_deferred_questions(
        self,
    ):
        verdicts = [
            "Q3 failed-delivery storage: ADR recorded; passes the test's hard-to-reverse part",
            "Q4 alert channel: no ADR; a process decision",
        ]
        text = self.brief(
            [
                self.rev(
                    1,
                    goal="Ship it.",
                    acceptance="- it ships",
                    adrVerdicts="\n".join(verdicts),
                )
            ],
            [self.confirm(2, 1)],
        )
        self.assertEqual(
            self.section(text, "ADR verdicts"), [f"- {x}" for x in verdicts]
        )
        self.assertLess(
            text.index("### ADR verdicts"), text.index("### Deferred questions")
        )
        rc, out = self.check(
            "--ledger", self.export("ledger"), "--brief", self.export("brief")
        )
        self.assertEqual(rc, 0, out)
        for absent in ({}, {"adrVerdicts": "- none"}):
            text = self.brief(
                [self.rev(1, goal="Ship it.", **absent)], [self.confirm(2, 1)]
            )
            self.assertNotIn("### ADR verdicts", text)

    def test_a_restated_deferred_of_none_is_no_entry(self):
        text = self.brief(
            [
                self.rev(
                    1, deferred="- none", planningOwned="- None.\n- cache key layout"
                )
            ],
            [self.confirm(2, 1)],
        )
        self.assertEqual(
            self.section(text, "Deferred questions"),
            ["- cache key layout; **arbiter: /planning:plan**"],
        )
        text = self.brief([self.rev(1, deferred="- none")], [self.confirm(2, 1)])
        self.assertEqual(self.section(text, "Deferred questions"), ["- none"])

    def test_the_goal_keeps_its_list_items_as_bullets_under_the_outcome(self):
        goal = (
            "Cut p75 load time\nto 2 s.\n"
            "- Intent (why, in the user's words): pages feel slow\n"
            "- Vision (where this heads): every page under 1 s\n"
            "- When goals conflict, prefer: speed\n"
            "- Finish line: in use — checked by the ward lead via the weekly report"
        )
        text = self.brief([self.rev(1, goal=goal)], [self.confirm(2, 1)])
        self.assertEqual(
            self.section(text, "Goal"),
            [
                "Cut p75 load time to 2 s.",
                "",
                "- Intent (why, in the user's words): pages feel slow",
                "- Vision (where this heads): every page under 1 s",
                "- When goals conflict, prefer: speed",
                "- Finish line: in use — checked by the ward lead via the weekly report",
            ],
        )

    def test_a_goal_with_no_finish_line_exports_not_settled_yet(self):
        text = self.brief(
            [self.rev(1, goal="Cut p75 load time to 2 s.")], [self.confirm(2, 1)]
        )
        self.assertEqual(
            self.section(text, "Goal"),
            ["Cut p75 load time to 2 s.", "", "- Finish line: not settled yet"],
        )

    def test_a_restated_deferral_of_a_user_reserved_row_keeps_its_arbiter(self):
        self.session(
            [question("Q1")],
            [event(1, "Q1", "accept"), self.confirm(2, 1)],
            restatements=[
                self.rev(
                    1,
                    deferred="- q2: which cap\n- the launch date, USER-RESERVED",
                    planningOwned="- Q1 follow-up wording",
                )
            ],
        )
        ledger = self.tmp / "reserved-ledger.md"
        ledger.write_text(
            LEDGER_HEAD + "- Q1 | answered | round 1 | Question Q1? | accepted\n"
            "- Q2 | deferred | round 1 | Which cap? | USER-RESERVED until the pilot\n",
            encoding="utf-8",
        )
        out = self.tmp / "reserved-brief.md"
        rc, msg = self.rp("export-brief", "--out", str(out), "--ledger", str(ledger))
        self.assertEqual(rc, 0, msg)
        lines = self.section(out.read_text(encoding="utf-8"), "Deferred questions")
        self.assertEqual(
            lines[1:],
            [
                "- q2: which cap; **arbiter: USER-RESERVED**",
                "- the launch date, USER-RESERVED; **arbiter: USER-RESERVED**",
                "- Q1 follow-up wording; **arbiter: /planning:plan**",
            ],
        )

    def test_a_deferral_routed_to_design_keeps_the_design_arbiter(self):
        self.session(
            [question("Q1")],
            [event(1, "Q1", "accept"), self.confirm(2, 1)],
            restatements=[
                self.rev(
                    1,
                    deferred="- Q2: cache topology\n- the module seam, /planning:design",
                )
            ],
        )
        ledger = self.tmp / "design-ledger.md"
        ledger.write_text(
            LEDGER_HEAD + "- Q1 | answered | round 1 | Question Q1? | accepted\n"
            "- Q2 | deferred | round 1 | Which topology? | below the interview's level; "
            "arbiter: /planning:design\n",
            encoding="utf-8",
        )
        out = self.tmp / "design-brief.md"
        rc, msg = self.rp("export-brief", "--out", str(out), "--ledger", str(ledger))
        self.assertEqual(rc, 0, msg)
        lines = self.section(out.read_text(encoding="utf-8"), "Deferred questions")
        self.assertTrue(lines[0].endswith("; **arbiter: /planning:design**"), lines[0])
        self.assertEqual(
            lines[1:],
            [
                "- Q2: cache topology; **arbiter: /planning:design**",
                "- the module seam, /planning:design; **arbiter: /planning:design**",
            ],
        )

    def test_no_restatement_is_stamped_unconfirmed_and_fails_the_gate(self):
        self.session([question("Q1")], [event(1, "Q1", "accept")])
        text = self.export("brief").read_text(encoding="utf-8")
        self.assertIn("- Restatement: UNCONFIRMED (no restatement posted)", text)
        self.assertEqual(
            self.section(text, "Goal"),
            ["Export test", "", "- Finish line: not settled yet"],
        )
        rc, out = self.check(
            "--ledger", self.export("ledger"), "--brief", self.export("brief")
        )
        self.assertEqual(rc, 1, out)
        self.assertIn("brief=unconfirmed status=incomplete", out)

    def test_every_page_export_names_its_page_title(self):
        restated = ([self.rev(1, goal="One.")], [self.confirm(2, 1)])
        for revs, verdicts in (([], []), restated):
            with self.subTest(restated=bool(revs)):
                text = self.brief(revs, verdicts)
                self.assertIn("- Page title: Export test", self.section(text, "TLDR"))

    def gate(self):
        return self.check(
            "--ledger", self.export("ledger"), "--brief", self.export("brief")
        )

    def test_a_confirmed_rev_without_a_goal_fails_the_gate_on_the_title_goal(self):
        text = self.brief([self.rev(1, acceptance="- a")], [self.confirm(2, 1)])
        self.assertIn("- Restatement: confirmed at rev 1,", text)
        self.assertEqual(
            self.section(text, "Goal"),
            ["Export test", "", "- Finish line: not settled yet"],
        )
        rc, out = self.gate()
        self.assertEqual(rc, 1, out)
        self.assertIn("brief=placeholder status=incomplete", out)
        self.assertIn("the Goal is the page title ('Export test'", out)

    def test_a_confirmed_rev_without_criteria_fails_the_gate_on_the_placeholder(self):
        text = self.brief([self.rev(1, goal="One.")], [self.confirm(2, 1)])
        self.assertIn("- none recorded in the interview surface", text)
        rc, out = self.gate()
        self.assertEqual(rc, 1, out)
        self.assertIn("brief=placeholder status=incomplete", out)
        self.assertIn("the acceptance criteria are the placeholder", out)

    def test_a_confirmed_rev_with_a_goal_and_criteria_passes_the_gate(self):
        self.brief([self.rev(1, goal="One.", acceptance="- a")], [self.confirm(2, 1)])
        rc, out = self.gate()
        self.assertEqual(rc, 0, out)
        self.assertIn("brief=ok status=clean", out)

    def test_restated_goal_constraints_and_scope_cannot_add_a_heading_or_fence(self):
        text = self.brief(
            [
                self.rev(
                    1,
                    problem="# Sneaky problem",
                    intent="# Sneaky intent",
                    goal="# Sneaky goal",
                    workSize="```\n### Sneaky size",
                    constraints="# Sneaky\n```\n~~~",
                    outOfScope="## Also sneaky",
                )
            ],
            [self.confirm(2, 1)],
        )
        headings = [x for x in text.splitlines() if x.startswith("#")]
        self.assertEqual(len(headings), 12, headings)
        self.assertFalse(
            any(x.startswith(("```", "~~~", "# Sneaky")) for x in text.splitlines())
        )

    def test_the_gate_fails_an_unconfirmed_brief_and_passes_a_confirmed_one(self):
        revs = [self.rev(1, goal="One."), self.rev(2, goal="Two.", acceptance="- two")]
        unconfirmed = self.brief(revs, [self.confirm(2, 1)])
        self.assertIn("UNCONFIRMED", unconfirmed)
        ledger = self.export("ledger")
        brief = self.export("brief")
        rc, out = self.check("--ledger", ledger, "--brief", brief)
        self.assertEqual(rc, 1, out)
        self.assertIn("brief=unconfirmed status=incomplete", out)
        self.brief(revs, [self.confirm(2, 2)])
        rc, out = self.check(
            "--ledger", self.export("ledger"), "--brief", self.export("brief")
        )
        self.assertEqual(rc, 0, out)
        self.assertIn("brief=ok", out)


class TestBriefDecisionsOnce(SessionCase):
    """Each decision reaches the Brief once, in its current form: a superseded row stays in the
    ledger, and an answered row the confirmed restatement carries adds no raw Constraints line."""

    OLD = ("Cache builds in S3?", "S3 cache", "Use the shared S3 bucket.")
    LONG = " ".join(["Keep the build cache on the runner's local disk."] * 8)

    def section(self, text, name):
        return text.split(f"### {name}")[1].split("###")[0].split("\n## ")[0]

    def confirmed(self, qs, events, **sections):
        """Rewrite the session with a confirmed rev 1 of sections; events may differ from the
        ones the recap was taken over."""
        confirm = {
            **event(len(events) + 1, None, "confirm-understanding", "confirm"),
            "contentRev": 1,
        }
        rev = {"rev": 1, "at": AT, "sections": sections}
        self.session(qs, [*events, confirm], restatements=[rev])
        return self.export("brief").read_text(encoding="utf-8")

    def gated(self, name, text, rc=0, verdict="brief=ok"):
        got, out = self.check(
            "--ledger", self.export("ledger"), "--brief", self.export("brief")
        )
        self.assertEqual(got, rc, out)
        self.assertIn(verdict, out)
        return name, text

    def briefs(self, constraints=""):
        """(name, Brief) without a restatement, then with a confirmed one whose decisions are
        the register recap, each gated as it is exported: Q1..Q28 all accepted, Q13 then
        superseded by Q28, Q13 with a confirmed commitment."""
        qs = [question(f"Q{i}") for i in range(1, 29)]
        title, short, rec = self.OLD
        qs[12].update(
            title=title,
            short=short,
            recommendation=rec,
            commits=["Bucket is shared"],
            supersededBy="Q28",
        )
        qs[27].update(
            title="Cache builds on local disk?",
            short="Local cache",
            recommendation="Use the runner's local disk.",
            supersedes="Q13",
        )
        events = [event(i, f"Q{i}", "accept") for i in range(1, 29)]
        events.append(event(29, "Q13", "confirm", alt="0"))
        self.session(qs, events)
        brief = self.export("brief").read_text(encoding="utf-8")
        out = [self.gated("no restatement", brief, 1, "brief=unconfirmed")]
        recap, fits = exporters.confirmation_recap(self.dir, 20000)
        self.assertTrue(fits)
        sections = {**RESTATED, "decisions": recap}
        if constraints:
            sections["constraints"] = constraints
        out.append(self.gated("restated", self.confirmed(qs, events, **sections)))
        return out

    def test_a_superseded_row_leaves_the_brief_and_its_replacement_appears_once(self):
        for name, text in self.briefs():
            with self.subTest(name):
                for where in ("Constraints", "Captured assumptions", "Out-of-scope"):
                    part = self.section(text, where)
                    for said in (*self.OLD, "Bucket is shared"):
                        self.assertNotIn(said, part, where)
                    self.assertNotRegex(part, r"\bQ13\b", where)
                q28 = [x for x in text.splitlines() if re.search(r"\bQ28\b", x)]
                self.assertEqual(len(q28), 1, q28)
                if name == "restated":
                    self.assertEqual(
                        self.section(text, "Constraints").strip(), "- none recorded"
                    )
                    self.assertTrue(q28[0].startswith("- Q28 answered: "), q28)
                    self.assertTrue(q28[0].endswith("; replaces Q13"), q28)
                    self.assertIn(q28[0], self.section(text, "Decisions"))

    def test_no_decision_line_appears_twice(self):
        for name, text in self.briefs(constraints="- stdlib only (Q2)"):
            with self.subTest(name):
                lines = [
                    x
                    for x in text.splitlines()
                    if x.startswith("- ") and re.search(r"\bQ[0-9]+\b", x)
                ]
                self.assertEqual(
                    sorted(x for x in set(lines) if lines.count(x) > 1), []
                )
                leads = [x.split()[1] for x in lines if re.match(r"^- Q[0-9]+\b", x)]
                twice = sorted({q for q in leads if leads.count(q) > 1})
                self.assertEqual(twice, [])
                answered = {f"Q{i}" for i in range(1, 29)} - {"Q13"}
                if name == "restated":
                    self.assertNotIn("- Q2 Short Q2:", text)
                    self.assertIn(
                        "- stdlib only (Q2)", self.section(text, "Constraints")
                    )
                self.assertEqual(set(leads), answered)

    def test_a_cut_stale_or_uncopied_restatement_line_keeps_the_row_line(self):
        long = " ".join(["Keep the build cache on the runner's local disk."] * 8)
        qs = [
            question("Q1", recommendation=long),
            *(question(f"Q{i}") for i in (2, 3, 4)),
        ]
        events = [event(i, f"Q{i}", "accept") for i in range(1, 5)]
        self.session(qs, events)
        recap, _ = exporters.confirmation_recap(self.dir, 20000)
        cut = [x for x in recap.splitlines() if x.startswith(("Q1 ", "Q2 "))]
        self.assertTrue(cut[0].endswith("…)"), cut)
        own = "Q3 Short Q3: accepted: Recommended answer for Q3."
        text = self.confirmed(
            qs,
            [*events, event(5, "Q2", "alt", alt="a")],
            decisions="\n".join(cut),
            constraints=f"- launch before Q4 2026\n- {own}",
        )
        constraints = self.section(text, "Constraints")
        self.assertIn(f"- Q1 Short Q1: accepted: {long}\n", constraints)
        self.assertIn("- Q2 Short Q2: alt a: Alt a of Q2\n", constraints)
        self.assertEqual(text.splitlines().count(f"- {own}"), 1)
        self.assertIn(
            "- Q4 Short Q4: accepted: Recommended answer for Q4.", constraints
        )

    def test_commitments_ticked_at_confirm_leave_one_line_in_its_final_status(self):
        qs = [
            question("Q1", commits=["One writer only"]),
            question("Q2", commits=["Retries stop at three"]),
            question("Q3"),
            question("Q4", recommendation=self.LONG, commits=["Cache stays local"]),
        ]
        events = [event(i, f"Q{i}", "accept") for i in (1, 2, 3, 4)]
        self.session(qs, events)
        recap, _ = exporters.confirmation_recap(self.dir, 20000)
        self.assertIn("Q1 open: ", recap)
        self.assertRegex(recap, r"Q4 open: .*…\)")
        text = self.confirmed(
            qs,
            [
                *events,
                event(5, "Q1", "confirm", alt="0"),
                event(6, "Q4", "confirm", alt="0"),
                event(7, "Q2", "alt", alt="a"),
            ],
            decisions=recap,
            **RESTATED,
        )
        q1 = [x for x in text.splitlines() if re.match(r"^- Q1\b", x)]
        self.assertEqual(
            q1,
            [
                "- Q1 answered: Question Q1? "
                "(accepted: Recommended answer for Q1.; confirmed: One writer only)"
            ],
        )
        self.assertIn(q1[0], self.section(text, "Decisions"))
        self.assertNotIn("Q1 open", text)
        self.assertIn("- Q2 open: ", self.section(text, "Decisions"))
        constraints = self.section(text, "Constraints")
        self.assertIn("- Q2 Short Q2: alt a: Alt a of Q2\n", constraints)
        q4 = [x for x in text.splitlines() if re.match(r"^- Q4\b", x)]
        self.assertEqual(
            q4,
            [
                f"- Q4 answered: Question Q4? "
                f"(accepted: {self.LONG}; confirmed: Cache stays local)"
            ],
        )
        self.gated("ticked", text)


class TestChangedRowsRecap(SessionCase):
    """confirmation_recap read from the ledger alone (the terminal lane) prints, in order, Needs
    your eye, Decided, Deferred, Changed after you first saw it, and Terms and ADRs, each part
    only when it has a line. A row's line names its topic (its topic:: tag, else its title's
    first clause within eight words) and never its question text or who answered it, carries
    Q<N> only where the user can change the row, and self-answered facts and agent-decided rows
    are one count line each. A data dir keeps the page's line per row."""

    LEDGER = (
        "# Interview ledger\n\n## Terminology matrix\n\n"
        "| Term | Definition | Source | Status |\n|---|---|---|---|\n"
        "| head SHA | the commit the branch points at | user, round 1 | agreed |\n"
        "| tip | the newest commit | user, round 2 | proposed |\n\n"
        "## Open-question register\n\n"
        "- Q1 | answered | round 1 | Share the cache? | answer:: accepted: share it; "
        "topic:: Caching\n"
        "- Q2 | answered | round 1 | Which runner image? | the slim image; topic:: Runners\n"
        "- Q3 | answered | round 1 | Keep the lock file? | answer:: hedged: keep it; "
        "note:: if the build stays under ten minutes\n"
        "- Q4 | deferred | round 2 | Who pays for storage? | arbiter: USER-RESERVED\n"
        "- Q5 | answered | round 2 | Cache size cap? (part of Q1) | answer:: accepted: 5 GB; "
        "topic:: Caching\n"
        "- Q6 | answered | round 2 | Evict old entries? | answered through Q1: evict after "
        "a week\n"
        "- Q7 | withdrawn | round 2 | Split the job? | answer:: archived: folded into Q1\n"
        "- Q8 | answered | round 3 | Retry flaky steps? | answer:: accepted: twice; "
        "topic:: Runners; reopened:: round 3\n"
        "- Q9 | answered | round 3 | Publish the report? | accepted: weekly\n\n"
        "## ADR outcomes\n\nChecked with the admission test.\n"
        "- Q1 (shared cache) | record: other repositories read it\n"
        "- every other decision | declined: easy to reverse\n\n"
        "## Reopened answers\n\n"
        "- Q8 | round 3 | was: accepted: once | fact: ci.md:4 says retries are cheap\n"
    )
    EYE: ClassVar[list[str]] = [
        "Q3 Keep the lock file: keep it; your condition: if the build stays under ten "
        "minutes",
        "Q4 Who pays for storage: left for you to decide later",
        "Q8 Runners: twice (changed from once after a new finding)",
    ]
    DECIDED: ClassVar[list[str]] = [
        "Caching: share it; Cache size cap: 5 GB; evict after a week (Q1)",
        "Runners: the slim image (Q2)",
        "Publish the report: weekly (Q9)",
    ]
    TERMS: ClassVar[list[str]] = [
        "head SHA: the commit the branch points at",
        "shared cache: record: other repositories read it",
        "every other decision: declined: easy to reverse",
    ]
    REALISTIC = HERE / "tests" / "fixtures" / "realistic-ledger.md"

    @staticmethod
    def sections(recap):
        """{section heading: [line without its `- `]} in print order; every line in a section."""
        out = {}
        for block in recap.rstrip("\n").split("\n\n") if recap else ():
            head, *lines = block.split("\n")
            stray = [x for x in lines if not x.startswith("- ")]
            if stray or not (head.startswith("**") and head.endswith("**")):
                raise AssertionError(f"not a section: {block!r}")
            out[head.strip("*")] = [x[2:] for x in lines]
        return out

    @staticmethod
    def register(*rows):
        return "# Interview ledger\n\n## Open-question register\n\n" + "".join(
            r + "\n" for r in rows
        )

    def test_the_ledger_alone_prints_the_parts_in_order(self):
        recap, fits = exporters.confirmation_recap(None, 20000, self.LEDGER)
        self.assertTrue(fits)
        got = self.sections(recap)
        self.assertEqual(list(got), ["Needs your eye", "Decided", "Terms and ADRs"])
        self.assertEqual(got["Needs your eye"], self.EYE)
        self.assertEqual(got["Decided"], self.DECIDED)
        self.assertEqual(got["Terms and ADRs"], self.TERMS)
        for word in (
            "::",
            "accepted",
            "hedged",
            "arbiter",
            "USER-RESERVED",
            "answered",
            "Share the cache",
            "Which runner image",
            "Split the job",
            "Checks",
            "?",
        ):
            self.assertNotIn(word, recap)

    def test_changed_rows_compare_against_the_first_recap_and_appear_once(self):
        first = exporters.first_recap_state(
            None, exporters.recap_rows(None, self.LEDGER)
        )
        second = self.LEDGER.replace("the slim image", "the full image")
        kept = exporters.first_recap_state(first, exporters.recap_rows(None, second))
        self.assertEqual(kept["Q2"], first["Q2"])
        third = (
            self.LEDGER.replace("the slim image", "the medium image")
            .replace("hedged: keep it", "hedged: drop it")
            .replace(
                "\n\n## ADR outcomes",
                "\n- Q10 | answered | round 3 | Name the job? | accepted: ci\n\n## ADR outcomes",
            )
        )
        recap, _ = exporters.confirmation_recap(None, 20000, third, kept)
        got = self.sections(recap)
        self.assertEqual(
            list(got),
            [
                "Needs your eye",
                "Decided",
                "Changed after you first saw it",
                "Terms and ADRs",
            ],
        )
        changed = got["Changed after you first saw it"]
        self.assertEqual(len(changed), 2, changed)
        self.assertEqual(
            changed[0], "Q2 Runners: the medium image (changed from the slim image)"
        )
        self.assertTrue(
            changed[1].startswith("Q3 Keep the lock file: drop it"), changed
        )
        self.assertIn("(changed from keep it", changed[1])
        self.assertEqual(got["Needs your eye"], self.EYE[1:])
        self.assertEqual(
            got["Decided"],
            [self.DECIDED[0], self.DECIDED[2], "Name the job: ci (Q10)"],
        )
        said = [x for lines in got.values() for x in lines]
        self.assertEqual(len(said), len(set(said)), said)

    def test_with_nothing_changed_there_is_no_changed_section(self):
        first = exporters.first_recap_state(
            None, exporters.recap_rows(None, self.LEDGER)
        )
        recap, _ = exporters.confirmation_recap(None, 20000, self.LEDGER, first)
        self.assertEqual(
            recap, exporters.confirmation_recap(None, 20000, self.LEDGER)[0]
        )

    def test_a_section_with_no_line_is_left_out(self):
        ledger = self.register(
            "- Q1 | answered | round 1 | Share the cache? | answer:: accepted: share it"
        )
        recap, _ = exporters.confirmation_recap(None, 20000, ledger)
        self.assertEqual(recap, "**Decided**\n- Share the cache: share it (Q1)\n")

    def test_a_topic_is_the_tag_else_the_title_cut_at_a_clause_or_eight_words(self):
        title = "Should the nightly build keep its cache between separate runner pools?"
        ledger = self.register(
            f"- Q1 | answered | round 1 | {title} | accepted: keep it",
            f"- Q2 | answered | round 1 | {title.replace('nightly', 'weekly')} | "
            "accepted: drop it; topic:: weekly cache",
            "- Q3 | answered | round 1 | Highlight block: bold headline, then labeled "
            "bullets? | accepted: yes",
            "- Q4 | answered | round 1 | Cache the lock file, or rebuild it each run? | "
            "accepted: cache it",
        )
        recap, _ = exporters.confirmation_recap(None, 20000, ledger)
        self.assertEqual(
            self.sections(recap)["Decided"],
            [
                "Should the nightly build keep its cache between: keep it (Q1)",
                "weekly cache: drop it (Q2)",
                "Highlight block: yes (Q3)",
                "Cache the lock file: cache it (Q4)",
            ],
        )
        self.assertNotIn("runner pools", recap)

    def test_answers_carry_no_provenance_quote_or_repeated_id(self):
        ledger = self.register(
            '- Q1 | answered | round 1 | Share the cache? | share it (user, round 1: "go '
            'with it")',
            "- Q2 | answered | round 1 | Cap its size? (part of Q1) | yes, 5 GB (accepted "
            "with Q1)",
            '- Q3 | answered | round 2 | Name the job? | ci, as the "build" lane (user, '
            "round 2) (Q3)",
        )
        recap, _ = exporters.confirmation_recap(None, 20000, ledger)
        self.assertEqual(
            self.sections(recap)["Decided"],
            [
                "Share the cache: share it; Cap its size: yes, 5 GB (Q1)",
                "Name the job: ci, as the build lane (Q3)",
            ],
        )

    def test_a_deferred_row_shows_its_arbiter(self):
        ledger = self.register(
            "- Q1 | deferred | round 1 | Which storage tier? | arbiter: the platform team; "
            "topic:: storage tier",
            "- Q2 | deferred | round 1 | Who pays? | arbiter: USER-RESERVED",
        )
        got = self.sections(exporters.confirmation_recap(None, 20000, ledger)[0])
        self.assertEqual(list(got), ["Needs your eye", "Deferred"])
        self.assertEqual(got["Deferred"], ["storage tier -> the platform team"])
        self.assertEqual(
            got["Needs your eye"], ["Q2 Who pays: left for you to decide later"]
        )

    def test_facts_are_one_count_line_and_agent_decided_rows_a_line_each(self):
        ledger = (
            self.register(
                "- Q1 | answered | round 1 | Share the cache? | accepted: share it",
                "- Q2 | answered | round 1 | Name the job? | ci; decided-by: agent",
                "- Q3 | answered | round 1 | Name the queue? | builds; decided-by: agent",
            )
            + "\n## Self-answered facts\n\n"
            + "- F1 | answered-from-evidence | runner image | slim | ci.md:3\n"
            + "- F2 | answered-from-evidence | disk size | 40 GB | ci.md:9\n"
        )
        ledger_label = "/var/planning/topic/interview-checklist.md"
        recap, _ = exporters.confirmation_recap(
            None, 20000, ledger, ledger=ledger_label
        )
        self.assertEqual(
            self.sections(recap)["Decided"],
            [
                "Share the cache: share it (Q1)",
                "Name the job: ci (Q2)",
                "Name the queue: builds (Q3)",
                f"Self-answered facts: 2, listed in {ledger_label}",
            ],
        )
        for hidden in ("runner image", "decided-by", "Decided by the agent"):
            self.assertNotIn(hidden, recap)

    def test_an_unattended_agent_row_shows_its_answer_without_the_marker(self):
        ledger = self.register(
            "- Q4 | answered | round 2 | Retry ceiling? | auto-resolved (unattended): 3, "
            "the sender's current config value; decided-by: agent; topic:: retry ceiling",
        )
        recap, _ = exporters.confirmation_recap(None, 20000, ledger)
        self.assertEqual(
            self.sections(recap)["Decided"],
            ["retry ceiling: 3, the sender's current config value (Q4)"],
        )
        self.assertNotIn("auto-resolved", recap)

    def test_rows_with_the_same_topic_and_answer_keep_a_line_each(self):
        ledger = self.register(
            "- Q1 | answered | round 1 | Cache build output? | accepted: yes; "
            "topic:: caching",
            "- Q2 | answered | round 1 | Cache dependencies? | accepted: yes; "
            "topic:: caching",
            "- Q3 | open | round 1 | Share the cache? | topic:: sharing",
            "- Q4 | open | round 1 | Compress cache entries? | topic:: sharing",
        )
        got = self.sections(exporters.confirmation_recap(None, 20000, ledger)[0])
        self.assertEqual(got["Decided"], ["caching: yes (Q1)", "caching: yes (Q2)"])
        self.assertEqual(
            got["Needs your eye"],
            ["Q3 sharing: no answer yet", "Q4 sharing: no answer yet"],
        )

    def test_a_reopened_agent_decided_row_needs_your_eye_and_the_rest_are_decided(self):
        ledger = self.register(
            "- Q1 | answered | round 1 | Name the job? | ci; decided-by: agent; "
            "reopened:: round 2",
            "- Q2 | answered | round 1 | Name the queue? | builds; decided-by: agent",
        )
        recap, _ = exporters.confirmation_recap(None, 20000, ledger)
        got = self.sections(recap)
        (eye,) = got["Needs your eye"]
        self.assertTrue(eye.startswith("Q1 Name the job: ci "), eye)
        self.assertEqual(got["Decided"], ["Name the queue: builds (Q2)"])
        self.assertNotIn("decided-by", recap)

    def test_a_changed_title_shows_the_first_answer_not_the_old_question(self):
        ledger = self.register(
            "- Q1 | answered | round 1 | Share the cache? | accepted: share it",
            "- Q2 | answered | round 1 | Which runner image for CI? | slim",
        )
        saved = {
            "Q1": "answered: Share the cache? (accepted: share it)",
            "Q2": "open: Which runner image? ()",
        }
        got = self.sections(exporters.confirmation_recap(None, 20000, ledger, saved)[0])
        self.assertEqual(
            got["Changed after you first saw it"],
            ["Q2 Which runner image for CI: slim (changed from no answer yet)"],
        )
        saved["Q2"] = "open: Which runner image? (slim"
        got = self.sections(exporters.confirmation_recap(None, 20000, ledger, saved)[0])
        self.assertEqual(
            got["Changed after you first saw it"],
            ["Q2 Which runner image for CI: slim"],
        )

    def test_adr_outcomes_with_no_record_collapse_to_one_line(self):
        ledger = (
            self.register(
                "- Q1 | answered | round 1 | Share the cache? | accepted: share it"
            )
            + "\n## ADR outcomes\n\n"
            + "- Q1 (shared cache) | ADR candidate, not checked\n"
            + "- every other decision | declined: easy to reverse\n"
        )
        got = self.sections(exporters.confirmation_recap(None, 20000, ledger)[0])
        self.assertEqual(got["Terms and ADRs"], ["ADRs: none recorded"])

    def test_commitments_fold_into_their_line_and_an_unconfirmed_one_needs_your_eye(
        self,
    ):
        ledger = self.register(
            "- Q1 | answered | round 1 | One writer? | answer:: accepted: yes; "
            "commitments:: +admins only; +no network",
            "- Q2 | open | round 1 | Two writers? | answer:: accepted: no; "
            "commitments:: +a lock; -a queue",
            "- Q3 | open | round 1 | Which runner image? |",
        ) + ("\n## Captured assumptions\n\n- Quality bar: production\n")
        recap, _ = exporters.confirmation_recap(None, 20000, ledger)
        got = self.sections(recap)
        self.assertEqual(list(got), ["Needs your eye", "Decided"])
        eye = got["Needs your eye"]
        self.assertEqual(len(eye), 3, eye)
        self.assertTrue(eye[0].startswith("Q2 Two writers: no; "), eye[0])
        self.assertLess(eye[0].index("a lock"), eye[0].index("a queue"))
        self.assertEqual(eye[1], "Q3 Which runner image: no answer yet")
        self.assertEqual(eye[2], "Quality bar: production")
        (one,) = got["Decided"]
        self.assertTrue(one.startswith("One writer: yes; "), one)
        self.assertTrue(one.endswith(" (Q1)"), one)
        self.assertLess(one.index("admins only"), one.index("no network"))
        self.assertNotIn("commitments", recap)

    def test_a_long_answer_is_never_cut_and_an_oversize_recap_says_so(self):
        long = " ".join(["Keep the build cache on the runner's local disk."] * 60)
        ledger = self.register(
            f"- Q1 | answered | round 1 | Where is the cache? | answer:: accepted: {long}"
        )
        recap, fits = exporters.confirmation_recap(None, 20000, ledger)
        self.assertIn(f"- Where is the cache: {long} (Q1)\n", recap)
        self.assertNotIn("…", recap)
        self.assertTrue(fits)
        recap, fits = exporters.confirmation_recap(None, 1000, ledger)
        self.assertIn(long, recap)
        self.assertFalse(fits)

    def test_a_ten_decision_recap_is_under_2500_characters(self):
        rows = [
            f"- Q{n} | answered | round {1 + n // 4} | Should step {n} of the release "
            f"pipeline reuse the shared build cache across runner pools? | accepted: yes, "
            f"step {n} reuses the shared cache, keyed on the lock file hash and the runner "
            f"image tag, and falls back to a cold fetch when the key misses; topic:: step {n}"
            for n in range(1, 11)
        ]
        recap, fits = exporters.confirmation_recap(None, 20000, self.register(*rows))
        self.assertTrue(fits)
        self.assertEqual(len(self.sections(recap)["Decided"]), 10)
        self.assertLess(len(recap), 2500)

    def test_a_ten_decision_recap_with_eight_agent_rows_is_under_2500_characters(self):
        fact = "(the build cache already keys on the lock file hash, ci/cache.yml:14)"
        rows = [
            f"- Q{n} | answered | round 1 | Should step {n} of the release pipeline "
            f"reuse the shared build cache? | yes, step {n} reuses it {fact}; "
            f"decided-by: agent; topic:: step {n} cache"
            for n in range(1, 9)
        ] + [
            f"- Q{n} | answered | round 1 | Should step {n} publish its artifacts? | "
            f"accepted: yes; topic:: step {n} publish"
            for n in (9, 10)
        ]
        recap, fits = exporters.confirmation_recap(None, 20000, self.register(*rows))
        self.assertTrue(fits)
        self.assertEqual(len(self.sections(recap)["Decided"]), 10)
        self.assertLess(len(recap), 2500)

    def test_a_realistic_ledger_recap_is_under_2500_characters(self):
        text = self.REALISTIC.read_text(encoding="utf-8")
        recap, _ = exporters.confirmation_recap(
            None, 20000, text, ledger="interview-checklist.md"
        )
        self.assertLess(len(recap), 2500)
        self.assertNotIn("(user,", recap)
        self.assertNotIn("accepted with", recap)
        self.assertNotIn('"', recap)
        got = self.sections(recap)
        self.assertEqual(
            list(got),
            ["Needs your eye", "Decided", "Deferred", "Terms and ADRs"],
        )
        self.assertEqual(
            [x.split(":", 1)[0] for x in got["Needs your eye"]],
            [
                "Q7 Which team owns the cache dashboard after launch",
                "Q8 Report the hit rate per pipeline in the",
                "Runner disks keep at least 20 GB free; revisit if a runner image grows past that.",
            ],
        )
        self.assertIn(
            "Self-answered facts: 58, listed in interview-checklist.md", got["Decided"]
        )
        self.assertEqual(
            got["Deferred"],
            ["Which storage tier holds the shared bucket -> the platform team"],
        )
        self.assertEqual(
            got["Terms and ADRs"],
            [
                "warm runner: a runner whose local disk still holds the previous job's cache",
                "ADRs: none recorded",
            ],
        )

    def test_a_state_saved_before_this_shape_shows_no_changed_line_for_an_unchanged_row(
        self,
    ):
        ledger = self.register(
            "- Q1 | answered | round 1 | Share the cache? | answer:: accepted: share it",
            "- Q2 | open | round 1 | Which runner image? |",
            "- Q3 | answered | round 2 | Keep the lock file? | keep it",
        )
        saved = {
            "Q1": "answered: Share the cache? (accepted: share it)",
            "Q2": "open: Which runner image? ()",
            "Q3": "answered: Keep the lock file? (keep it)",
        }
        recap, _ = exporters.confirmation_recap(None, 20000, ledger, saved)
        self.assertNotIn("Changed after you first saw it", recap)
        moved = ledger.replace("Which runner image? |", "Which runner image? | slim")
        recap, _ = exporters.confirmation_recap(None, 20000, moved, saved)
        self.assertEqual(
            self.sections(recap)["Changed after you first saw it"],
            ["Q2 Which runner image: slim (changed from no answer yet)"],
        )

    def test_a_real_ledger_reads_in_plain_words(self):
        text = SESSION_LEDGER.read_text(encoding="utf-8")
        recap, fits = exporters.confirmation_recap(None, 20000, text)
        self.assertTrue(fits)
        got = self.sections(recap)
        self.assertEqual(
            list(got), ["Needs your eye", "Decided", "Deferred", "Terms and ADRs"]
        )
        self.assertEqual(
            got["Deferred"],
            ["Layout and template details the sweep found -> /planning:design"],
        )
        self.assertNotIn("…", recap)
        answers = got["Needs your eye"] + got["Decided"] + got["Deferred"]
        self.assertFalse([x for x in answers if "(user," in x or '"' in x], answers)
        for marker in (
            "::",
            "answered through",
            "accepted:",
            "withdrawn",
            "arbiter",
            "Q30",
        ):
            self.assertNotIn(marker, recap)
        rows = {
            f"Q{n}": (title, res)
            for n, _, _, title, res, _ in exporters.parse_register(text)
        }
        q31_answer = rows["Q31"][1].split(" (user,")[0]
        (q31,) = [x for x in got["Needs your eye"] if x.startswith("Q31 ")]
        self.assertIn(f": {q31_answer}; ", q31)
        cited = (
            rows["Q18"][1].removeprefix("answered through Q31: ").split(" (user,")[0]
        )
        self.assertGreater(q31.index(cited), q31.index(q31_answer))
        self.assertNotIn("Q18", recap)
        self.assertIn(
            "Where is the limit set: an account setting with a team default. "
            "Basis: docs/settings.md:40-52 (Q7)",
            got["Decided"],
        )
        for n, (title, _) in rows.items():
            if len(title.split()) > 8 or "," in title:
                self.assertNotIn(title.rstrip("?"), recap, n)
        said = [x for lines in got.values() for x in lines]
        self.assertEqual(len(said), len(set(said)), said)

    def test_a_page_answer_since_the_last_recap_is_the_changed_row(self):
        qs = [question(f"Q{i}") for i in (1, 2, 3)]
        self.session(qs, [event(1, "Q1", "accept")])
        since = exporters.recap_state(exporters.recap_rows(self.dir))
        self.session(qs, [event(1, "Q1", "accept"), event(2, "Q2", "alt", alt="a")])
        recap, fits = exporters.confirmation_recap(self.dir, 20000, since=since)
        self.assertTrue(fits)
        lines = recap.splitlines()
        self.assertEqual(len(lines), 2, lines)
        self.assertTrue(lines[0].startswith("Q2 answered: "), lines)
        self.assertEqual(
            lines[1], "Unchanged since the last recap (2): 1 answered, 1 open"
        )


class TestSupersededCommitments(SessionCase):
    """A commitment list a later revise replaced never reaches the Brief."""

    def test_only_the_replacing_list_is_a_named_risk(self):
        self.session(
            [question("Q1", commits=["PR 1 ships the parser", "PR 6 ships docs"])],
            [event(1, "Q1", "accept"), event(2, "Q1", "confirm", alt="0")],
        )
        ops = self.tmp / "revise.json"
        ops.write_text(
            json.dumps(
                {
                    "ops": [
                        {
                            "op": "revise",
                            "id": "Q1",
                            "commits": ["One PR ships everything"],
                            "force": True,
                        }
                    ]
                }
            ),
            encoding="utf-8",
        )
        rc, out = self.rp("apply", "--file", str(ops))
        self.assertEqual(rc, 0, out)
        text = self.export("brief").read_text(encoding="utf-8")
        self.assertIn("risk: One PR ships everything (unconfirmed); from Q1", text)
        self.assertNotIn("PR 1", text)
        self.assertNotIn("PR 6", text)
        self.assertIn("- 0 commitments confirmed; 1 unconfirmed", text)


class TestResolvedOwnAnswer(SessionCase):
    """A resolution is the row's answer and the user's words its note, through every export."""

    TYPED = "YES I AGREE DAMMIT"
    READ = "2.0 s or less at p75"

    def resolved(self):
        self.session(
            [question("Q1", commits=["Measure at p75"]), question("Q2")],
            [event(1, "Q1", "own", text=self.TYPED), event(2, "Q2", "accept")],
        )
        ops = self.tmp / "reply.json"
        ops.write_text(
            json.dumps({"ops": [{"op": "reply", "id": "Q1", "resolution": self.READ}]}),
            encoding="utf-8",
        )
        rc, out = self.rp("apply", "--file", str(ops))
        self.assertEqual(rc, 0, out)

    def row(self, ledger):
        return register_rows(ledger)[0]

    def test_the_ledger_row_answers_with_the_resolution_and_notes_the_typed_words(self):
        self.resolved()
        row = self.row(self.export("ledger"))
        self.assertIn(
            f"answer:: free-text: {self.READ}; note:: {self.TYPED}; commitments::", row
        )

    def test_the_brief_gives_the_resolution_and_labels_the_typed_words_a_note(self):
        self.resolved()
        text = self.export("brief").read_text(encoding="utf-8")
        self.assertIn(
            f"- Q1 Short Q1: free-text: {self.READ}; note: {self.TYPED}", text
        )

    def test_a_later_answer_does_not_inherit_the_resolution(self):
        self.resolved()
        responses = json.loads((self.dir / "responses.json").read_text("utf-8"))
        events = responses["events"]
        events.append(
            {
                **event(3, "Q1", "own", text="Actually, p95."),
                "at": "2026-09-25T10:00:00Z",
            }
        )
        doc = json.loads((self.dir / "questions.json").read_text("utf-8"))
        self.session(doc["questions"], events)
        row = self.row(self.export("ledger"))
        self.assertIn("answer:: free-text: Actually, p95.", row)
        self.assertNotIn(self.READ, row)
        self.assertNotIn("note::", row)

    def test_an_exported_resolution_round_trips_through_import_ledger(self):
        self.resolved()
        first = self.export("ledger")
        again = self.tmp / "again"
        again.mkdir()
        rc, out = self.rp("import-ledger", "--ledger", str(first), d=again)
        self.assertEqual(rc, 0, out)
        self.assertEqual(self.row(self.export("ledger", d=again)), self.row(first))
        text = self.export("brief", d=again).read_text(encoding="utf-8")
        self.assertIn(f"free-text: {self.READ}; note: {self.TYPED}", text)

    def test_a_set_aside_answer_does_not_use_the_resolution(self):
        self.resolved()
        ops = self.tmp / "wait.json"
        ops.write_text(
            json.dumps(
                {
                    "ops": [
                        {"op": "wait", "id": "Q1", "waitsOn": "a figure", "by": "user"}
                    ]
                }
            ),
            encoding="utf-8",
        )
        rc, out = self.rp("apply", "--file", str(ops))
        self.assertEqual(rc, 0, out)
        row = self.row(self.export("ledger"))
        self.assertIn(f"aside:: free-text: {self.TYPED}", row)
        self.assertNotIn(self.READ, row)


class TestRevisedAccept(SessionCase):
    """A recommendation revised after an accept sets the accept aside: the row is open and names
    the text the user accepted until they accept again."""

    OLD = "Recommended answer for Q1."
    NEW = "Use the lock."

    def apply(self, *ops):
        path = self.tmp / f"ops-{len(list(self.tmp.iterdir()))}.json"
        path.write_text(json.dumps({"ops": list(ops)}), encoding="utf-8")
        rc, out = self.rp("apply", "--file", str(path))
        self.assertEqual(rc, 0, out)

    def revised(self):
        self.session(
            [question("Q1"), question("Q2")], [event(1, "Q1", "accept", text="fine")]
        )
        self.apply(
            {
                "op": "revise",
                "id": "Q1",
                "rec": self.NEW,
                "affects": "none",
                "keepAlternatives": True,
                "seq": 1,
            }
        )

    def row(self, ledger):
        return register_rows(ledger)[0]

    def test_the_row_is_open_and_names_the_accepted_text(self):
        self.revised()
        row = self.row(self.export("ledger"))
        self.assertIn("| open |", row)
        self.assertIn(f"note:: fine; aside:: accepted: {self.OLD}", row)
        self.assertNotIn(self.NEW, row)
        self.assertNotIn("answer::", row)

    def test_the_set_aside_accept_round_trips_through_import_ledger(self):
        self.revised()
        first = self.export("ledger")
        again = self.tmp / "again"
        again.mkdir()
        rc, out = self.rp("import-ledger", "--ledger", str(first), d=again)
        self.assertEqual(rc, 0, out)
        self.assertEqual(self.row(self.export("ledger", d=again)), self.row(first))

    def test_accepting_again_counts_the_new_text(self):
        self.revised()
        self.apply({"op": "record-terminal", "id": "Q1", "decision": "accept"})
        row = self.row(self.export("ledger"))
        self.assertIn("| answered |", row)
        self.assertIn(f"answer:: accepted: {self.NEW}", row)
        self.assertNotIn("aside::", row)


class TestBriefIntent(SessionCase):
    """The Brief's Intent, above its Goal: the restated intent paragraph, then the user's own
    words from each live ask, note and own event and each note typed on a choice; an answered
    row's basis is its `why:` line."""

    INTENT = "Ship it so I stop babysitting builds."

    def section(self, text, name):
        return text.split(f"### {name}\n")[1].split("###")[0].strip().splitlines()

    def test_intent_holds_the_live_asks_and_note_verbatim_before_the_goal(self):
        events = [
            event(1, "Q1", "ask", text="Does the cache survive a runner restart?"),
            event(
                2, None, "note", text="I mostly care about the nightly job | not PRs."
            ),
            {
                **event(3, "Q2", "ask", text="Skip the cache entirely?"),
                "withdrawn": True,
            },
            event(4, "Q2", "ask", text="Which bucket holds it?"),
            event(5, "Q3", "own", text="Keep it on local disk."),
        ]
        events, revs = confirmed(events, intent=self.INTENT)
        self.session([question(f"Q{i}") for i in (1, 2, 3)], events, restatements=revs)
        text = self.export("brief").read_text(encoding="utf-8")
        headings = [x for x in text.splitlines() if x.startswith("#")]
        self.assertLess(headings.index("### Intent"), headings.index("### Goal"))
        self.assertEqual(
            self.section(text, "Intent"),
            [
                self.INTENT,
                "",
                "- Q1 asked: Does the cache survive a runner restart?",
                "- note: I mostly care about the nightly job | not PRs.",
                "- Q2 asked: Which bucket holds it?",
                "- Q3 own answer: Keep it on local disk.",
            ],
        )
        self.assertNotIn("Skip the cache entirely?", text)

    def test_an_undone_own_answer_is_left_out_and_no_intent_reads_none_stated(self):
        events = [
            event(1, "Q1", "own", text="First try."),
            {**event(2, "Q1", "undo"), "undoSeq": 1},
            event(3, "Q1", "own", text="Second try."),
        ]
        self.session([question("Q1")], events)
        text = self.export("brief").read_text(encoding="utf-8")
        self.assertEqual(
            self.section(text, "Intent"),
            ["none stated", "", "- Q1 own answer: Second try."],
        )
        self.assertNotIn("First try.", text)

    def test_a_note_typed_on_a_choice_is_listed_once_and_a_bare_choice_is_not(self):
        events = [
            event(1, "Q1", "ask", text="Does it cover forks?"),
            event(2, "Q2", "accept", text="Fine  for\nnow."),
            event(3, "Q3", "alt", alt="b", text="Only on weekends."),
            event(4, "Q4", "hedged", text="Only if the lock is cheap."),
            event(5, "Q5", "accept"),
            event(6, "Q6", "own", text="Keep it on local disk."),
            event(7, "Q3", "alt", alt="b", text="Only on weekends."),
        ]
        self.session([question(f"Q{i}") for i in range(1, 7)], events)
        text = self.export("brief").read_text(encoding="utf-8")
        self.assertEqual(
            self.section(text, "Intent"),
            [
                "none stated",
                "",
                "- Q1 asked: Does it cover forks?",
                "- Q2 accepted with note: Fine for now.",
                "- Q3 chose (b) with note: Only on weekends.",
                "- Q4 accepted on condition: Only if the lock is cheap.",
                "- Q6 own answer: Keep it on local disk.",
            ],
        )

    def test_a_repeated_ask_or_note_is_listed_each_time(self):
        events = [
            event(1, "Q1", "ask", text="Why?"),
            event(2, None, "note", text="Nightly only."),
            event(3, "Q1", "ask", text="Why?"),
            event(4, None, "note", text="Nightly only."),
        ]
        self.session([question("Q1")], events)
        text = self.export("brief").read_text(encoding="utf-8")
        self.assertEqual(
            self.section(text, "Intent"),
            [
                "none stated",
                "",
                "- Q1 asked: Why?",
                "- note: Nightly only.",
                "- Q1 asked: Why?",
                "- note: Nightly only.",
            ],
        )

    def test_the_note_that_gave_the_intent_is_not_repeated(self):
        events = [
            event(1, None, "note", text="Ship it  so I stop\nbabysitting builds."),
            event(2, None, "note", text="Nightly only."),
        ]
        events, revs = confirmed(events, intent=self.INTENT)
        self.session([question("Q1")], events, restatements=revs)
        text = self.export("brief").read_text(encoding="utf-8")
        self.assertEqual(
            self.section(text, "Intent"), [self.INTENT, "", "- note: Nightly only."]
        )

    def test_an_answered_row_with_a_basis_exports_a_why_line(self):
        basis = "The runner disk is wiped nightly."
        events, revs = confirmed(
            [
                event(1, "Q1", "accept"),
                event(2, "Q2", "accept"),
                event(3, "Q3", "accept"),
                event(4, "Q4", "alt", alt="a"),
            ],
            constraints="- Q2 accepted: Recommended answer for Q2.",
        )
        self.session(
            [
                question("Q1", basis=basis),
                question("Q2", basis="Shared buckets leak between forks."),
                question("Q3"),
                question("Q4", basis="Why the recommendation wins."),
            ],
            events,
            restatements=revs,
        )
        text = self.export("brief").read_text(encoding="utf-8")
        constraints = self.section(text, "Constraints")
        self.assertEqual(
            constraints,
            [
                "- Q2 accepted: Recommended answer for Q2.",
                "  - Q2 why: Shared buckets leak between forks.",
                "- Q1 Short Q1: accepted: Recommended answer for Q1.",
                f"  - why: {basis}",
                "- Q3 Short Q3: accepted: Recommended answer for Q3.",
                "- Q4 Short Q4: alt a: Alt a of Q4",
            ],
        )

    def test_a_row_a_restated_decision_carries_has_its_why_under_that_line(self):
        events, revs = confirmed(
            [event(1, "Q1", "accept"), event(2, "Q2", "accept")],
            decisions="- Q2 accepted: Recommended answer for Q2.",
        )
        self.session(
            [
                question("Q1"),
                question("Q2", basis="Shared buckets leak between forks."),
            ],
            events,
            restatements=revs,
        )
        text = self.export("brief").read_text(encoding="utf-8")
        self.assertNotIn("Q2 why", "\n".join(self.section(text, "Constraints")))
        self.assertEqual(
            self.section(text, "Decisions"),
            [
                "- Q2 accepted: Recommended answer for Q2.",
                "  - Q2 why: Shared buckets leak between forks.",
            ],
        )


class TestConfirmsAgainstAnEarlierList(unittest.TestCase):
    def test_a_confirm_at_or_below_commits_since_seq_does_not_tick(self):
        q = question("Q1", commits=["A", "B"], commitsSinceSeq=5)
        old = [event(4, "Q1", "confirm", alt="0"), event(5, "Q1", "confirm", alt="1")]
        self.assertEqual(exporters.commitments(q, old), ([], ["A", "B"]))
        later = [*old, event(6, "Q1", "confirm", alt="1")]
        self.assertEqual(exporters.commitments(q, later), (["B"], ["A"]))


class TestConfirmedInTheTerminal(SessionCase):
    def test_commits_confirmed_by_claude_count_as_confirmed(self):
        qs = [
            question(
                "Q1",
                commits=["One writer only", "No network"],
                commitsConfirmed=[{"index": 1, "reason": "said in chat", "at": AT}],
            )
        ]
        self.session(qs, [event(1, "Q1", "accept"), event(2, "Q1", "confirm", alt="0")])
        brief = self.export("brief").read_text(encoding="utf-8")
        self.assertIn("- 2 commitments confirmed; 0 unconfirmed", brief)
        self.assertIn("confirmed: One writer only; No network", brief)
        self.assertNotIn("confirmed on Q1", brief)
        [row] = register_rows(self.export("ledger"))
        self.assertIn("commitments:: +One writer only; +No network", row)


PENDING = "pending agent validation"


class TestAcceptAuditExport(SessionCase):
    """An accept an accept-audit made exports as accepted pending agent validation."""

    def audited(self, extra=(), terminal=None):
        items = [{"id": "Q1", "contentRev": 0}, {"id": "Q2", "contentRev": 0}]
        qs = [
            question("Q1", commits=["One writer only"], **(terminal or {})),
            question("Q2"),
            question("Q3"),
        ]
        events = [
            {**event(1, None, "accept-audit", alt="1"), "items": items},
            {**event(2, "Q1", "accept"), "auditSeq": 1},
            {**event(3, "Q2", "accept"), "auditSeq": 1},
            event(4, "Q3", "accept"),
            *extra,
        ]
        self.session(qs, events)

    def test_audit_accepts_carry_the_note_and_a_hand_accept_does_not(self):
        self.audited()
        ledger = self.export("ledger")
        q1, q2, q3 = register_rows(ledger)
        self.assertIn(
            f"| open | round 1 | Question Q1? | answer:: accepted: Recommended answer for "
            f"Q1.; note:: {PENDING}; commitments:: -One writer only",
            q1,
        )
        self.assertIn(f"note:: {PENDING}", q2)
        self.assertRegex(q3, r"\| answer:: accepted: Recommended answer for Q3\.$")
        rc, out = self.check("--ledger", ledger)
        self.assertEqual(rc, 1, out)
        self.assertIn("open=1", out)
        brief = self.export("brief").read_text(encoding="utf-8")
        self.assertIn("- Q3 Short Q3: accepted: Recommended answer for Q3.\n", brief)

    def test_commitments_stay_unconfirmed(self):
        self.audited()
        brief = self.export("brief").read_text(encoding="utf-8")
        self.assertIn("- 0 commitments confirmed; 1 unconfirmed", brief)
        self.assertIn("- risk: One writer only (unconfirmed); from Q1", brief)

    def test_a_later_decision_or_terminal_answer_reads_as_its_own(self):
        later = "2099-01-01T00:00:00Z"
        self.audited(
            extra=[event(5, "Q2", "alt", alt="a")],
            terminal={
                "terminal": {"decision": "accept", "text": "", "updatedAt": later}
            },
        )
        q1, q2, _ = register_rows(self.export("ledger"))
        self.assertNotIn(PENDING, q1)
        self.assertIn("alt a: Alt a of Q2", q2)
        self.assertNotIn(PENDING, q2)

    def test_the_note_survives_import_and_re_export(self):
        self.audited()
        ledger = self.export("ledger")
        rows = register_rows(ledger)
        fresh = self.tmp / "fresh"
        fresh.mkdir()
        rc, out = self.rp("import-ledger", "--ledger", str(ledger), d=fresh)
        self.assertEqual(rc, 0, out)
        self.assertEqual(register_rows(self.export("ledger", d=fresh)), rows)


class TestCommitmentsCarriedByAnswerKind(SessionCase):
    """Accept and hedged carry a recommendation's commitments; an own answer and an alt replace
    the recommendation and carry none, and a defer carries none."""

    def test_only_accept_carries_risks(self):
        qs = [question(f"Q{i}", commits=[f"Part of Q{i}"]) for i in range(1, 5)]
        events = [
            event(1, "Q1", "accept"),
            event(2, "Q2", "alt", alt="a"),
            event(3, "Q3", "own", text="My words."),
            event(4, "Q4", "defer"),
        ]
        self.session(qs, events)
        brief = self.export("brief").read_text(encoding="utf-8")
        self.assertIn("- 0 commitments confirmed; 1 unconfirmed", brief)
        self.assertIn("- risk: Part of Q1 (unconfirmed); from Q1", brief)
        for n in (2, 3, 4):
            self.assertNotIn(f"Part of Q{n}", brief)
        report = self.export("report").read_text(encoding="utf-8")
        risks = report.split("<h2>Named risks</h2>", 1)[1]
        self.assertIn("Part of Q1", risks)
        self.assertNotIn("Part of Q2", risks)
        self.assertNotIn("Part of Q3", risks)

    def test_an_own_answer_drops_a_ticked_commitment_of_the_recommendation_it_replaced(
        self,
    ):
        qs = [question("Q1", commits=["Cleanup runs after the nightly report"])]
        events = [
            event(1, "Q1", "accept"),
            event(2, "Q1", "confirm", alt="0"),
            event(3, "Q1", "own", text="Run it at 03:00, after backups finish."),
        ]
        self.session(qs, events)
        brief = self.export("brief").read_text(encoding="utf-8")
        self.assertIn("- 0 commitments confirmed; 0 unconfirmed", brief)
        self.assertIn("free-text: Run it at 03:00, after backups finish.", brief)
        self.assertNotIn("nightly report", brief)
        self.assertIn(
            "commitments:: +Cleanup runs after the nightly report",
            register_rows(self.export("ledger"))[0],
        )


class TestAutoHandledAccepts(SessionCase):
    """A plain accept the server handled at save time exports the same as one the agent handled."""

    def outputs(self, auto):
        qs = [question("Q1", commits=["One writer only"]), question("Q2")]
        plain = [event(1, "Q1", "accept"), event(3, "Q2", "accept")]
        events = [
            *[{**e, "autoHandled": True} if auto else e for e in plain],
            event(2, "Q1", "confirm", alt="0"),
        ]
        self.session(qs, sorted(events, key=lambda e: e["seq"]))
        if not auto:
            doc = json.loads((self.dir / "questions.json").read_text(encoding="utf-8"))
            doc["handledSeq"] = 3
            (self.dir / "questions.json").write_text(json.dumps(doc), encoding="utf-8")
        ledger = self.export("ledger")
        synced = self.tmp / f"synced-{auto}.md"
        synced.write_text(ledger.read_text(encoding="utf-8"), encoding="utf-8")
        rc, out = self.rp("sync-ledger", "--ledger", str(synced))
        self.assertEqual(rc, 0, out)
        return (
            ledger.read_text(encoding="utf-8"),
            self.export("brief").read_text(encoding="utf-8"),
            synced.read_text(encoding="utf-8"),
        )

    def test_ledger_brief_and_sync_ledger_match_either_way(self):
        by_agent = self.outputs(auto=False)
        by_server = self.outputs(auto=True)
        self.assertEqual(by_server, by_agent)
        self.assertIn("answer:: accepted: ", by_server[0])


class TestExportReport(SessionCase):
    def test_report_is_self_contained_html(self):
        svg = "<svg xmlns='http://www.w3.org/2000/svg'><script>alert(1)</script></svg>"
        qs = [
            question("Q1", visuals=[{"id": "v1", "format": "svg", "content": svg}]),
            question("Q2", title="See https://example.com/doc for <b>why</b>"),
        ]
        self.session(
            qs, [event(1, "Q1", "accept"), event(2, None, "note", text="Ends mid")]
        )
        doc = json.loads((self.dir / "questions.json").read_text(encoding="utf-8"))
        doc["visuals"] = [
            {
                "id": "v2",
                "scope": "all",
                "title": "Flow",
                "kind": "mermaid",
                "content": "graph TD; A-->B",
            },
            {
                "id": "v3",
                "scope": "all",
                "title": "Page",
                "format": "html",
                "content": "<p>hi</p>",
            },
            {
                "id": "v4",
                "scope": "all",
                "title": "Doc",
                "format": "markdown",
                "file": "doc.md",
            },
        ]
        (self.dir / "questions.json").write_text(json.dumps(doc), encoding="utf-8")
        text = self.export("report").read_text(encoding="utf-8")

        class Walk(html.parser.HTMLParser):
            def __init__(self):
                super().__init__()
                self.tags, self.iframes = [], []

            def handle_starttag(self, tag, attrs):
                self.tags.append(tag)
                if tag == "iframe":
                    self.iframes.append(dict(attrs))

        w = Walk()
        w.feed(text)
        w.close()
        self.assertIn("table", w.tags)
        self.assertNotIn("script", w.tags)
        self.assertNotIn("link", w.tags)
        self.assertEqual(len(w.iframes), 2)
        for f in w.iframes:
            self.assertEqual(f.get("sandbox"), "")
            self.assertIn("srcdoc", f)
        for qid in ("Q1", "Q2"):
            self.assertIn(qid, text)
        self.assertIn("graph TD; A--&gt;B", text)
        self.assertIn("doc.md", text)
        self.assertNotIn("<b>why</b>", text)
        data = (self.dir / "questions.json").read_text(encoding="utf-8")
        for url in re.findall(r"https?://[^\s\"'<>&]+", text):
            self.assertIn(url, data)

    def test_report_head_carries_a_csp_with_no_network_source(self):
        svg = (
            "<svg xmlns='http://www.w3.org/2000/svg'>"
            "<image href='http://127.0.0.1:9/x.png' width='10' height='10'/></svg>"
        )
        page = "<img src='http://127.0.0.1:9/y.png'>"
        qs = [
            question(
                "Q1",
                visuals=[
                    {"id": "v1", "format": "svg", "content": svg},
                    {"id": "v2", "format": "html", "content": page},
                ],
            )
        ]
        self.session(qs, [event(1, "Q1", "accept")])
        text = self.export("report").read_text(encoding="utf-8")

        class Head(html.parser.HTMLParser):
            def __init__(self):
                super().__init__()
                self.in_head, self.csp, self.srcdocs = False, [], []

            def handle_starttag(self, tag, attrs):
                a = dict(attrs)
                if tag == "head":
                    self.in_head = True
                if (
                    tag == "meta"
                    and self.in_head
                    and (a.get("http-equiv") or "").lower() == "content-security-policy"
                ):
                    self.csp.append(a.get("content") or "")
                if tag == "iframe":
                    self.srcdocs.append(a.get("srcdoc"))

            def handle_endtag(self, tag):
                if tag == "head":
                    self.in_head = False

        h = Head()
        h.feed(text)
        h.close()
        self.assertEqual(len(h.csp), 1, text[:400])
        csp = h.csp[0]
        self.assertIn("default-src 'none'", csp)
        self.assertNotIn("http", csp.lower())
        self.assertEqual(h.srcdocs, [svg, page])


class TestReadableResolutions(SessionCase):
    """The Brief and the report show an escaped row's resolution unescaped, as plain text; the
    ledger keeps the escaped row, and it still imports."""

    def test_brief_and_report_show_escaped_rows_as_plain_text(self):
        seeded = {
            "Q7": {
                "status": "superseded-by-plan",
                "round": 1,
                "resolution": "plan proposes: new | one; was: old; two",
                "proposal": ["new | one", "old; two"],
            }
        }
        qs = [
            question("Q1", commits=["One | writer; only", "No\tnetwork"]),
            question("Q2"),
            question("Q3"),
            question("Q4"),
            question(
                "Q5",
                commits=["Keep | it", "Drop; it"],
                archived={"why": "Off.", "at": AT},
            ),
            question(
                "Q6",
                waiting=True,
                waitsOn="a | lookup; later",
                terminal={"decision": "accept", "text": "why; not", "updatedAt": AT},
            ),
            question("Q7"),
        ]
        events = [
            event(1, "Q1", "accept", text="only for v1; revisit later"),
            event(2, "Q1", "confirm", alt="0"),
            event(3, "Q2", "alt", alt="a", text="with a note"),
            event(4, "Q3", "own", text="Use A | B; not C"),
            event(5, "Q4", "defer", text="after the pilot"),
            event(6, "Q5", "confirm", alt="0"),
        ]
        self.session(
            qs, events, meta={"title": "Readable", "seededFrom": {"rows": seeded}}
        )
        plain = [
            "accepted: Recommended answer for Q1.; note: only for v1; revisit later; "
            "confirmed: One / writer; only",
            "alt a: Alt a of Q2; note: with a note",
            "free-text: Use A / B; not C",
            "deferred: after the pilot; arbiter: USER-RESERVED",
            "archived: Off.; confirmed: Keep / it",
            "waits on: a / lookup; later; answer: accepted: Recommended answer for Q6.; "
            "note: why; not",
            "plan proposes: new / one; was: old; two",
        ]
        brief = self.export("brief").read_text(encoding="utf-8")
        constraints = brief.split("### Constraints")[1].split("###")[0]
        for n, i in (("Q2", 1), ("Q3", 2)):
            self.assertIn(f"- {n} Short {n}: {plain[i]}\n", constraints)
        self.assertNotIn("Q1", constraints)
        scope = brief.split("### Out-of-scope")[1].split("###")[0]
        self.assertIn(f"- Q5 Question Q5?: {plain[4]}\n", scope)
        self.assertNotIn("confirmed on Q1", brief)
        self.assertIn("- Q1 confirmed so far: One / writer; only\n", brief)
        self.assertIn("- risk: No network (unconfirmed); from Q1\n", brief)
        report = self.export("report").read_text(encoding="utf-8")
        cells = [html.unescape(c) for c in re.findall(r"<td>([^<]*)</td></tr>", report)]
        self.assertEqual(cells, plain)
        for text in (brief, html.unescape(report)):
            self.assertNotIn("commitments::", text)
            self.assertNotIn("\\|", text)
        ledger = self.export("ledger")
        rows = register_rows(ledger)
        self.assertIn(
            "answer:: accepted: Recommended answer for Q1.; note:: only", rows[0]
        )
        self.assertTrue(
            rows[0].endswith("; commitments:: +One \\| writer\\; only; -No\\tnetwork"),
            rows[0],
        )
        self.assertTrue(
            rows[4].endswith("; commitments:: +Keep \\| it; -Drop\\; it"), rows[4]
        )
        self.assertIn("hold:: claude a \\| lookup\\; later", rows[5])
        self.assertIn("proposal:: new \\| one; was:: old\\; two", rows[6])
        fresh = self.tmp / "fresh"
        fresh.mkdir()
        rc, out = self.rp("import-ledger", "--ledger", str(ledger), d=fresh)
        self.assertEqual(rc, 0, out)
        self.assertEqual(register_rows(self.export("ledger", d=fresh)), rows)


class TestReportFileVisuals(SessionCase):
    SVG = "<svg xmlns='http://www.w3.org/2000/svg'><text>filemark</text></svg>"
    PNG = bytes.fromhex("89504e470d0a1a0a0000000d49484452")

    def report(self, *visuals):
        self.session(
            [question("Q1", visuals=list(visuals))], [event(1, "Q1", "accept")]
        )
        return self.export("report").read_text(encoding="utf-8")

    def test_archived_visuals_are_left_out(self):
        gone = {"why": "old", "at": "2026-01-01T00:00:00Z"}
        text = self.report(
            {"id": "v1", "format": "markdown", "content": "kept-body"},
            {
                "id": "v2",
                "format": "markdown",
                "content": "gone-body",
                "archived": gone,
            },
        )
        self.assertIn("kept-body", text)
        self.assertNotIn("gone-body", text)

    def iframes(self, text):
        class Walk(html.parser.HTMLParser):
            def __init__(self):
                super().__init__()
                self.found = []

            def handle_starttag(self, tag, attrs):
                if tag == "iframe":
                    self.found.append(dict(attrs))

        w = Walk()
        w.feed(text)
        w.close()
        return w.found

    def test_file_svg_is_inlined_into_a_sandboxed_srcdoc(self):
        (self.dir / "diagrams").mkdir()
        (self.dir / "diagrams" / "flow.svg").write_text(self.SVG, encoding="utf-8")
        text = self.report({"id": "v1", "format": "svg", "file": "diagrams/flow.svg"})
        frames = self.iframes(text)
        self.assertEqual(len(frames), 1)
        self.assertEqual(frames[0].get("sandbox"), "")
        self.assertEqual(frames[0].get("srcdoc"), self.SVG)
        self.assertIn("diagrams/flow.svg", text)

    def test_scripted_html_names_the_missing_javascript(self):
        scripted = "<div id=m></div><SCRIPT>m.textContent = 'x'</SCRIPT>"
        text = self.report(
            {"id": "v1", "format": "html", "content": scripted},
            {"id": "v2", "format": "html", "content": "<p>static</p>"},
        )
        frames = self.iframes(text)
        self.assertEqual([f.get("sandbox") for f in frames], ["", ""])
        self.assertEqual(frames[0].get("srcdoc"), scripted)
        self.assertEqual(text.count("This visual needs JavaScript"), 1)
        self.assertLess(
            text.index("This visual needs JavaScript"), text.index("<iframe")
        )

    def test_file_image_becomes_a_data_url(self):
        (self.dir / "flow.png").write_bytes(self.PNG)
        text = self.report({"id": "v1", "format": "image", "file": "flow.png"})
        url = "data:image/png;base64," + base64.b64encode(self.PNG).decode("ascii")
        self.assertIn(f'src="{url}"', text)

    def test_file_outside_the_data_dir_keeps_the_path_line(self):
        (self.tmp / "x.svg").write_text(self.SVG, encoding="utf-8")
        text = self.report({"id": "v1", "format": "svg", "file": "../x.svg"})
        self.assertEqual(self.iframes(text), [])
        self.assertNotIn("filemark", text)
        self.assertIn("<code>../x.svg</code>", text)

    def test_missing_file_keeps_the_path_line(self):
        text = self.report({"id": "v1", "format": "svg", "file": "missing.svg"})
        self.assertEqual(self.iframes(text), [])
        self.assertIn("<code>missing.svg</code>", text)


class TestImportLedger(SessionCase):
    """AC29: import-ledger then export-ledger round-trips with no decision lost."""

    def test_round_trip(self):
        qs = [
            question("J1", commits=["Kept"]),
            question("J2"),
            question("J3"),
            question("J4"),
            question("J5", archived={"why": "Pruned.", "at": AT}),
            question("K1"),
        ]
        events = [
            event(1, "J1", "accept", text="fine"),
            event(2, "J1", "confirm", alt="0"),
            event(3, "J2", "alt", alt="b"),
            event(4, "J3", "own", text="Own | words"),
            event(5, "J4", "defer", text="later"),
        ]
        self.session(qs, events)
        first = self.export("ledger")
        fresh = self.tmp / "fresh"
        fresh.mkdir()
        rc, out = self.rp("import-ledger", "--ledger", str(first), d=fresh)
        self.assertEqual(rc, 0, out)
        second = self.export("ledger", d=fresh)
        self.assertEqual(register_rows(first), register_rows(second))
        rc, out = self.rp("validate", d=fresh)
        self.assertEqual(rc, 0, out)
        doc = json.loads((fresh / "questions.json").read_text(encoding="utf-8"))
        self.assertIn("seededFrom", doc["meta"])
        j1 = next(q for q in doc["questions"] if q["id"] == "J1")
        self.assertEqual(j1["terminal"]["decision"], "accept")
        self.assertEqual(j1["history"][-1]["by"], "user-terminal")
        self.assertIn("Seeded from ledger", j1["history"][-1]["text"])
        k1 = next(q for q in doc["questions"] if q["id"] == "K1")
        self.assertNotIn("terminal", k1)
        self.assertEqual(
            next(q for q in doc["questions"] if q["id"] == "J5")["archived"]["why"],
            "Pruned.",
        )

    def test_the_seeded_count_agrees_with_its_noun(self):
        for rows, said in (
            (1, "seeded 1 question from"),
            (2, "seeded 2 questions from"),
        ):
            ledger = self.tmp / f"count-{rows}.md"
            ledger.write_text(
                "# Interview ledger\n\n## Open-question register\n\n"
                + "".join(
                    f"- Q{i} | open | round 1 | Ask {i}? |\n"
                    for i in range(1, rows + 1)
                ),
                encoding="utf-8",
            )
            fresh = self.tmp / f"fresh-{rows}"
            fresh.mkdir()
            rc, out = self.rp("import-ledger", "--ledger", str(ledger), d=fresh)
            self.assertEqual(rc, 0, out)
            self.assertIn(said, out)

    def test_a_user_hold_reopens_an_imported_answer_even_after_it_clears(self):
        ledger = self.tmp / "seed-ledger.md"
        ledger.write_text(
            "# Interview ledger\n\n## Open-question register\n\n"
            "- Q1 | answered | round 1 | Who reads? | accepted: everyone\n"
            "- Q2 | answered | round 1 | Who writes? | accepted: admins\n",
            encoding="utf-8",
        )
        rc, out = self.rp("import-ledger", "--ledger", str(ledger))
        self.assertEqual(rc, 0, out)
        ops = self.tmp / "ops.json"
        for op in (
            {"op": "wait", "id": "Q2", "by": "user", "waitsOn": "who really writes"},
            {"op": "wait", "id": "Q2", "clear": True},
        ):
            ops.write_text(json.dumps({"ops": [op]}), encoding="utf-8")
            rc, out = self.rp("apply", "--file", str(ops))
            self.assertEqual(rc, 0, out)
            ledger = self.export("ledger")
            rows = register_rows(ledger)
            self.assertTrue(rows[1].startswith("- Q2 | open |"), rows)
            self.assertTrue(rows[0].startswith("- Q1 | answered |"), rows)
            rc, out = self.check("--ledger", ledger)
            self.assertEqual(rc, 1, out)
            self.assertIn("open=1", out)

    def apply(self, *ops, d=None):
        path = self.tmp / "ops.json"
        path.write_text(json.dumps({"ops": list(ops)}), encoding="utf-8")
        rc, out = self.rp("apply", "--file", str(path), d=d)
        self.assertEqual(rc, 0, out)

    def test_a_held_row_round_trips_with_its_hold_and_the_answer_it_keeps(self):
        ledger = self.tmp / "seed-ledger.md"
        ledger.write_text(
            "# Interview ledger\n\n## Open-question register\n\n"
            "- Q1 | answered | round 1 | Who reads? | accepted: everyone\n"
            "- Q2 | open | round 1 | Who writes? |\n"
            "- Q3 | open | round 1 | Retention? |\n",
            encoding="utf-8",
        )
        rc, out = self.rp("import-ledger", "--ledger", str(ledger))
        self.assertEqual(rc, 0, out)
        self.apply(
            {"op": "wait", "id": "Q1", "waitsOn": "the benchmark"},
            {"op": "wait", "id": "Q2", "waitsOn": "a lookup of the owners"},
            {"op": "wait", "id": "Q3", "by": "user", "waitsOn": "your call"},
        )
        first = self.export("ledger")
        rows = register_rows(first)
        self.assertEqual(
            rows,
            [
                "- Q1 | open | round 1 | Who reads? | hold:: claude the benchmark; answer:: accepted: everyone",
                "- Q2 | open | round 1 | Who writes? | hold:: claude a lookup of the owners",
                "- Q3 | open | round 1 | Retention? | hold:: user your call",
            ],
        )
        fresh = self.tmp / "fresh"
        fresh.mkdir()
        rc, out = self.rp("import-ledger", "--ledger", str(first), d=fresh)
        self.assertEqual(rc, 0, out)
        self.assertEqual(register_rows(self.export("ledger", d=fresh)), rows)
        rc, out = self.rp("validate", d=fresh)
        self.assertEqual(rc, 0, out)
        qs = {
            q["id"]: q
            for q in json.loads((fresh / "questions.json").read_text(encoding="utf-8"))[
                "questions"
            ]
        }
        self.assertEqual(
            (qs["Q1"]["waitsOn"], qs["Q1"]["terminal"]["decision"]),
            ("the benchmark", "accept"),
        )
        self.assertEqual(qs["Q3"]["waitingBy"], "user")
        self.apply(
            {"op": "wait", "id": "Q1", "clear": True},
            {"op": "wait", "id": "Q2", "clear": True},
            d=fresh,
        )
        self.assertEqual(
            register_rows(self.export("ledger", d=fresh))[:2],
            [
                "- Q1 | answered | round 1 | Who reads? | answer:: accepted: everyone",
                "- Q2 | open | round 1 | Who writes? |",
            ],
        )

    def test_a_hold_text_with_the_row_delimiters_round_trips_escaped(self):
        ledger = self.tmp / "seed-ledger.md"
        ledger.write_text(
            "# Interview ledger\n\n## Open-question register\n\n"
            "- Q1 | answered | round 1 | Who reads? | accepted: everyone\n"
            "- Q2 | open | round 1 | Who writes? |\n",
            encoding="utf-8",
        )
        rc, out = self.rp("import-ledger", "--ledger", str(ledger))
        self.assertEqual(rc, 0, out)
        path = self.tmp / "ops.json"
        path.write_text(
            json.dumps(
                {
                    "ops": [
                        {
                            "op": "wait",
                            "id": "Q2",
                            "waitsOn": "vendor quote; answer: pending",
                        }
                    ]
                }
            ),
            encoding="utf-8",
        )
        rc, out = self.rp("apply", "--file", str(path))
        self.assertEqual(rc, 0, out)
        self.apply(
            {"op": "wait", "id": "Q1", "waitsOn": "vendor quote; answer: pending"}
        )
        rows = register_rows(self.export("ledger"))
        self.assertEqual(
            rows,
            [
                "- Q1 | open | round 1 | Who reads? | hold:: claude vendor quote\\; answer: pending; answer:: accepted: everyone",
                "- Q2 | open | round 1 | Who writes? | hold:: claude vendor quote\\; answer: pending",
            ],
        )
        fresh = self.tmp / "fresh"
        fresh.mkdir()
        rc, out = self.rp(
            "import-ledger", "--ledger", str(self.export("ledger")), d=fresh
        )
        self.assertEqual(rc, 0, out)
        qs = {
            q["id"]: q
            for q in json.loads((fresh / "questions.json").read_text(encoding="utf-8"))[
                "questions"
            ]
        }
        self.assertEqual(
            [qs[i].get("waitsOn") for i in ("Q1", "Q2")],
            ["vendor quote; answer: pending"] * 2,
        )
        self.assertNotIn("terminal", qs["Q2"])
        self.apply(
            {"op": "wait", "id": "Q1", "clear": True},
            {"op": "wait", "id": "Q2", "clear": True},
            d=fresh,
        )
        self.assertEqual(
            register_rows(self.export("ledger", d=fresh)),
            [
                "- Q1 | answered | round 1 | Who reads? | answer:: accepted: everyone",
                "- Q2 | open | round 1 | Who writes? |",
            ],
        )

    def test_a_held_row_keeps_its_confirmed_commitments_apart_from_its_hold(self):
        self.session([question("Q1", commits=["One writer only", "No network"])], [])
        self.apply(
            {"op": "wait", "id": "Q1", "waitsOn": "the benchmark"},
            {
                "op": "confirm-commitments",
                "id": "Q1",
                "indices": [0],
                "reason": "said in chat",
            },
        )
        rows = register_rows(self.export("ledger"))
        self.assertEqual(
            rows,
            [
                "- Q1 | open | round 1 | Question Q1? | hold:: claude the benchmark; commitments:: +One writer only; -No network"
            ],
        )
        fresh = self.tmp / "fresh"
        fresh.mkdir()
        rc, out = self.rp(
            "import-ledger", "--ledger", str(self.export("ledger")), d=fresh
        )
        self.assertEqual(rc, 0, out)
        rc, out = self.rp("validate", d=fresh)
        self.assertEqual(rc, 0, out)
        [q] = json.loads((fresh / "questions.json").read_text(encoding="utf-8"))[
            "questions"
        ]
        self.assertEqual(q["waitsOn"], "the benchmark")
        self.assertEqual(
            exporters.commitments(q, []), (["One writer only"], ["No network"])
        )
        self.assertEqual(register_rows(self.export("ledger", d=fresh)), rows)
        self.apply({"op": "wait", "id": "Q1", "clear": True}, d=fresh)
        self.assertEqual(
            register_rows(self.export("ledger", d=fresh)),
            [
                "- Q1 | open | round 1 | Question Q1? | "
                "commitments:: +One writer only; -No network"
            ],
        )

    def test_a_legacy_held_row_is_read_without_unescaping(self):
        ledger = self.tmp / "seed-ledger.md"
        ledger.write_text(
            "# Interview ledger\n\n## Open-question register\n\n"
            "- Q1 | open | round 1 | Where? | waits on: C:\\new\\tmp; answer: accepted: yes\n"
            "- Q2 | open | round 1 | Who? | awaiting user: a\\;b; confirmed: One; Two\n",
            encoding="utf-8",
        )
        rc, out = self.rp("import-ledger", "--ledger", str(ledger))
        self.assertEqual(rc, 0, out)
        qs = json.loads((self.dir / "questions.json").read_text(encoding="utf-8"))[
            "questions"
        ]
        self.assertEqual(qs[0]["waitsOn"], "C:\\new\\tmp")
        self.assertEqual(qs[0]["terminal"]["decision"], "accept")
        self.assertEqual((qs[1]["waitsOn"], qs[1]["waitingBy"]), ("a\\;b", "user"))
        self.assertEqual(qs[1]["commits"], ["One", "Two"])
        self.assertEqual(
            register_rows(self.export("ledger")),
            [
                "- Q1 | open | round 1 | Where? | hold:: claude C:\\\\new\\\\tmp; answer:: accepted: yes",
                "- Q2 | open | round 1 | Who? | hold:: user a\\\\\\;b; commitments:: +One; +Two",
            ],
        )

    def test_an_escaped_row_keeps_an_unknown_escape_literal(self):
        ledger = self.tmp / "seed-ledger.md"
        ledger.write_text(
            "# Interview ledger\n\n## Open-question register\n\n"
            "- Q1 | open | round 1 | Where? | waits on:: a\\qb\\;c\\u2028d\\zz; confirmed: \n",
            encoding="utf-8",
        )
        rc, out = self.rp("import-ledger", "--ledger", str(ledger))
        self.assertEqual(rc, 0, out)
        [q] = json.loads((self.dir / "questions.json").read_text(encoding="utf-8"))[
            "questions"
        ]
        self.assertEqual(q["waitsOn"], "a\\qb;c\u2028d\\zz")
        self.assertEqual(q["commits"], [""])

    def test_a_confirmed_row_with_a_leading_separator_still_imports(self):
        rows = [
            "- Q1 | open | round 1 | Where? | ; confirmed: One",
            "- Q2 | open | round 1 | Who? | confirmed: A; C",
        ]
        ledger = self.tmp / "seed-ledger.md"
        ledger.write_text(
            "# Interview ledger\n\n## Open-question register\n\n"
            + "\n".join(rows)
            + "\n",
            encoding="utf-8",
        )
        rc, out = self.rp("import-ledger", "--ledger", str(ledger))
        self.assertEqual(rc, 0, out)
        self.assertEqual(
            register_rows(self.export("ledger")),
            [
                "- Q1 | open | round 1 | Where? | commitments:: +One",
                "- Q2 | open | round 1 | Who? | commitments:: +A; +C",
            ],
        )
        qs = json.loads((self.dir / "questions.json").read_text(encoding="utf-8"))[
            "questions"
        ]
        self.assertEqual(
            [exporters.commitments(q, []) for q in qs],
            [(["One"], []), (["A", "C"], [])],
        )

    def test_an_open_row_round_trips_its_confirmed_commitments(self):
        self.session([question("Q1", commits=["A; b", "C|d  e\\", "Unticked"])], [])
        self.apply(
            {
                "op": "confirm-commitments",
                "id": "Q1",
                "indices": [0, 1],
                "reason": "chat",
            }
        )
        rows = register_rows(self.export("ledger"))
        self.assertEqual(
            rows,
            [
                "- Q1 | open | round 1 | Question Q1? | "
                "commitments:: +A\\; b; +C\\|d  e\\\\; -Unticked"
            ],
        )
        fresh = self.tmp / "fresh"
        fresh.mkdir()
        rc, out = self.rp(
            "import-ledger", "--ledger", str(self.export("ledger")), d=fresh
        )
        self.assertEqual(rc, 0, out)
        rc, out = self.rp("validate", d=fresh)
        self.assertEqual(rc, 0, out)
        doc = json.loads((fresh / "questions.json").read_text(encoding="utf-8"))
        [q] = doc["questions"]
        self.assertEqual(
            exporters.commitments(q, []), (["A; b", "C|d  e\\"], ["Unticked"])
        )
        self.assertNotIn("Q1", doc["meta"]["seededFrom"]["rows"])
        self.assertEqual(register_rows(self.export("ledger", d=fresh)), rows)

    def test_an_escaped_confirmed_row_keeps_empty_commitments(self):
        ledger = self.tmp / "seed-ledger.md"
        ledger.write_text(
            "# Interview ledger\n\n## Open-question register\n\n"
            "- Q1 | open | round 1 | One? | confirmed::\n"
            "- Q2 | open | round 1 | Two? | confirmed:: A;\n",
            encoding="utf-8",
        )
        rc, out = self.rp("import-ledger", "--ledger", str(ledger))
        self.assertEqual(rc, 0, out)
        qs = json.loads((self.dir / "questions.json").read_text(encoding="utf-8"))[
            "questions"
        ]
        self.assertEqual([q["commits"] for q in qs], [[""], ["A", ""]])

    def test_an_answered_row_round_trips_its_confirmed_commitments(self):
        commits = ["A; b", "confirmed::", "confirmed:: x", "", "Unticked"]
        ticked = [{"index": i, "reason": "chat", "at": AT} for i in range(4)]
        terminals = [
            {"decision": "accept", "text": "fine; really"},
            {"decision": "alt", "alt": "a", "text": "a note"},
            {"decision": "own", "text": "mine"},
            {"decision": "defer", "text": "later"},
        ]
        qs = [
            question(
                f"Q{i}",
                commits=commits,
                commitsConfirmed=ticked,
                terminal=dict(t, updatedAt=AT),
            )
            for i, t in enumerate(terminals, 1)
        ]
        own = {"decision": "own", "updatedAt": AT}
        qs += [
            question("Q5", terminal=dict(own, text="mine; confirmed:: y")),
            question("Q6", terminal=dict(own, text="mine; confirmed::")),
            question(
                "Q7",
                commits=[""],
                commitsConfirmed=ticked[:1],
                terminal=dict(own, text="mine; confirmed::"),
            ),
            question("Q8", archived={"why": "Pruned.", "at": AT}, commits=["A; b"]),
        ]
        qs[-1]["commitsConfirmed"] = ticked[:1]
        self.session(qs, [])
        rows = register_rows(self.export("ledger"))
        tail = "; commitments:: +A\\; b; +confirmed::; +confirmed:: x; +; -Unticked"
        self.assertEqual(
            rows,
            [
                "- Q1 | open | round 1 | Question Q1? | answer:: accepted: Recommended "
                "answer for Q1.; note:: fine\\; really" + tail,
                "- Q2 | answered | round 1 | Question Q2? | answer:: alt a: Alt a of Q2; "
                "note:: a note" + tail,
                "- Q3 | answered | round 1 | Question Q3? | answer:: free-text: mine"
                + tail,
                "- Q4 | deferred | round 1 | Question Q4? | answer:: deferred: later"
                + tail,
                "- Q5 | answered | round 1 | Question Q5? | answer:: free-text: mine\\; "
                "confirmed:: y",
                "- Q6 | answered | round 1 | Question Q6? | answer:: free-text: mine\\; "
                "confirmed::",
                "- Q7 | answered | round 1 | Question Q7? | answer:: free-text: mine\\; "
                "confirmed::; commitments:: +",
                "- Q8 | withdrawn | round 1 | Question Q8? | answer:: archived: Pruned.; "
                "commitments:: +A\\; b",
            ],
        )
        fresh = self.tmp / "fresh"
        fresh.mkdir()
        rc, out = self.rp(
            "import-ledger", "--ledger", str(self.export("ledger")), d=fresh
        )
        self.assertEqual(rc, 0, out)
        rc, out = self.rp("validate", d=fresh)
        self.assertEqual(rc, 0, out)
        self.assertEqual(register_rows(self.export("ledger", d=fresh)), rows)
        got = json.loads((fresh / "questions.json").read_text(encoding="utf-8"))
        confirmed = commits[:4]
        self.assertEqual(
            [exporters.commitments(q, [])[0] for q in got["questions"]],
            [confirmed] * 4 + [[], [], [""], ["A; b"]],
        )
        self.assertEqual(
            [q["terminal"]["text"] for q in got["questions"][4:7]],
            ["mine; confirmed:: y", "mine; confirmed::", "mine; confirmed::"],
        )

    def test_an_unheld_answer_round_trips_its_text_and_note(self):
        terminals = [
            {"decision": "accept", "text": "keep it; short"},
            {"decision": "alt", "alt": "a", "text": "a | note"},
            {"decision": "own", "text": "two  spaces\nand | a pipe"},
            {"decision": "defer", "text": "after the audit; maybe"},
            {"decision": "accept"},
            {"decision": "own", "text": "plain words"},
        ]
        qs = [
            question(f"Q{i}", terminal=dict(t, updatedAt=AT))
            for i, t in enumerate(terminals, 1)
        ]
        self.session(qs, [])
        first = self.export("ledger")
        rows = register_rows(first)
        self.assertEqual(
            rows,
            [
                "- Q1 | answered | round 1 | Question Q1? | answer:: accepted: Recommended "
                "answer for Q1.; note:: keep it\\; short",
                "- Q2 | answered | round 1 | Question Q2? | answer:: alt a: Alt a of Q2; "
                "note:: a \\| note",
                "- Q3 | answered | round 1 | Question Q3? | answer:: free-text: two  "
                "spaces\\nand \\| a pipe",
                "- Q4 | deferred | round 1 | Question Q4? | answer:: deferred: after the "
                "audit\\; maybe",
                "- Q5 | answered | round 1 | Question Q5? | answer:: accepted: Recommended "
                "answer for Q5.",
                "- Q6 | answered | round 1 | Question Q6? | answer:: free-text: plain words",
            ],
        )
        rc, out = self.check("--ledger", first)
        self.assertIn("deferred=1 blocked=0 withdrawn=0 answered=5", out)
        fresh = self.tmp / "fresh"
        fresh.mkdir()
        rc, out = self.rp("import-ledger", "--ledger", str(first), d=fresh)
        self.assertEqual(rc, 0, out)
        rc, out = self.rp("validate", d=fresh)
        self.assertEqual(rc, 0, out)
        self.assertEqual(register_rows(self.export("ledger", d=fresh)), rows)
        self.assertEqual(load_state(fresh), load_state(self.dir))

    def test_a_hedged_answer_exports_its_condition_and_round_trips(self):
        qs = [
            question("Q1", commits=["Runs weekly"]),
            question(
                "Q2",
                terminal={
                    "decision": "hedged",
                    "text": "if a; b holds",
                    "updatedAt": AT,
                },
            ),
            question("Q3"),
        ]
        ev = [event(1, "Q1", "hedged", text="only if the lock is cheap")]
        ev.append(event(2, "Q3", "accept", text="fine"))
        self.session(qs, ev)
        first = self.export("ledger")
        rows = register_rows(first)
        self.assertEqual(
            rows,
            [
                "- Q1 | open | round 1 | Question Q1? | answer:: hedged: Recommended "
                "answer for Q1.; note:: only if the lock is cheap; commitments:: -Runs weekly",
                "- Q2 | answered | round 1 | Question Q2? | answer:: hedged: Recommended "
                "answer for Q2.; note:: if a\\; b holds",
                "- Q3 | answered | round 1 | Question Q3? | answer:: accepted: Recommended "
                "answer for Q3.; note:: fine",
            ],
        )
        fresh = self.tmp / "fresh"
        fresh.mkdir()
        rc, out = self.rp("import-ledger", "--ledger", str(first), d=fresh)
        self.assertEqual(rc, 0, out)
        rc, out = self.rp("validate", d=fresh)
        self.assertEqual(rc, 0, out)
        self.assertEqual(register_rows(self.export("ledger", d=fresh)), rows)
        got = json.loads((fresh / "questions.json").read_text(encoding="utf-8"))
        self.assertEqual(
            [
                (q["terminal"]["decision"], q["terminal"]["text"])
                for q in got["questions"]
            ],
            [
                ("hedged", "only if the lock is cheap"),
                ("hedged", "if a; b holds"),
                ("accept", "fine"),
            ],
        )

    def test_a_hedged_row_lists_its_condition_in_the_brief(self):
        self.session(
            [question("Q1")], [event(1, "Q1", "hedged", text="only if it is cheap")]
        )
        brief = self.export("brief").read_text(encoding="utf-8")
        self.assertIn(
            "- Q1 Short Q1: hedged: Recommended answer for Q1.; note: only if it is cheap",
            brief,
        )
        self.assertIn("1 answered", brief)

    def test_a_held_hedged_answer_keeps_its_condition_and_round_trips(self):
        self.session(
            [question("Q1", waiting=True, waitsOn="the lookup")],
            [event(1, "Q1", "hedged", text="only if it is cheap")],
        )
        first = self.export("ledger")
        rows = register_rows(first)
        self.assertIn(
            "hold:: claude the lookup; answer:: hedged: Recommended answer for Q1.; "
            "note:: only if it is cheap",
            rows[0],
        )
        fresh = self.tmp / "fresh"
        fresh.mkdir()
        rc, out = self.rp("import-ledger", "--ledger", str(first), d=fresh)
        self.assertEqual(rc, 0, out)
        self.assertEqual(register_rows(self.export("ledger", d=fresh)), rows)

    def test_a_hedged_answer_with_no_condition_is_refused_on_import(self):
        ledger = self.tmp / "hedged.md"
        ledger.write_text(
            "## Open-question register\n\n"
            "- Q1 | answered | round 1 | T? | answer:: hedged: Do it\n",
            encoding="utf-8",
        )
        rc, out = self.rp("import-ledger", "--ledger", str(ledger))
        self.assertNotEqual(rc, 0)
        self.assertIn("hedged answer with no condition", out)

    def test_the_legacy_free_text_hedge_still_imports_as_own(self):
        ledger = self.tmp / "legacy.md"
        ledger.write_text(
            "## Open-question register\n\n"
            "- Q1 | answered | round 1 | T? | answer:: free-text: hedged: Do it if cheap\n",
            encoding="utf-8",
        )
        rc, out = self.rp("import-ledger", "--ledger", str(ledger))
        self.assertEqual(rc, 0, out)
        got = json.loads((self.dir / "questions.json").read_text(encoding="utf-8"))
        terminal = got["questions"][0]["terminal"]
        self.assertEqual(
            (terminal["decision"], terminal["text"]), ("own", "hedged: Do it if cheap")
        )

    def test_an_escaped_answer_that_contradicts_its_row_is_refused(self):
        for i, row in enumerate(
            [
                "answered | round 1 | Who? | answer:: deferred: later",
                "deferred | round 1 | Who? | answer:: accepted: x; arbiter: USER-RESERVED",
                "deferred | round 1 | Who? | answer:: deferred: later; note:: x",
                "answered | round 1 | Who? | answer:: free-text: x; arbiter: USER-RESERVED",
                "answered | round 1 | Who? | answer:: accepted: x; why: y",
            ]
        ):
            with self.subTest(row=row):
                d = self.tmp / f"bad-{i}"
                d.mkdir()
                ledger = self.tmp / f"bad-{i}.md"
                ledger.write_text(
                    "# Interview ledger\n\n## Open-question register\n\n"
                    f"- Q1 | {row}\n",
                    encoding="utf-8",
                )
                rc, out = self.rp("import-ledger", "--ledger", str(ledger), d=d)
                self.assertNotEqual(rc, 0, out)
                self.assertIn("refused", out)

    def test_a_named_row_with_an_unknown_or_contradictory_field_is_refused(self):
        for i, (row, error) in enumerate(
            [
                (
                    "open | round 1 | Who? | hold:: claude x; arbiter:: y",
                    "unknown field 'arbiter'",
                ),
                (
                    "open | round 1 | Who? | hld:: claude vendor; commitments:: +One",
                    "unknown field 'hld'",
                ),
                (
                    "open | round 1 | Who? | Hold:: claude x; commitments:: +One",
                    "unknown field 'Hold'",
                ),
                (
                    "open | round 1 | Who? | hld2:: claude x; commitments:: +One",
                    "unknown field 'hld2'",
                ),
                (
                    "open | round 1 | Who? | 2fa:: claude x; commitments:: +One",
                    "unknown field '2fa'",
                ),
                (
                    "open | round 1 | Who? | _hold:: claude x; commitments:: +One",
                    "unknown field '_hold'",
                ),
                (
                    "answered | round 1 | Who? | answer:: accepted: x; aside:: accepted: y",
                    "contradictory fields 'answer' and 'aside'",
                ),
                (
                    "superseded-by-plan | round 1 | Who? | proposal:: x",
                    "contradictory fields 'proposal' and 'was'",
                ),
                (
                    "answered | round 1 | Who? | answer:: accepted: x; note:: a; note:: b",
                    "field 'note' repeated or out of order",
                ),
                (
                    "answered | round 1 | Who? | note:: a; answer:: accepted: x",
                    "field 'answer' repeated or out of order",
                ),
                (
                    "open | round 1 | Who? | commitments:: +A; B",
                    "unmarked commitment 'B' in field 'commitments'",
                ),
                (
                    "answered | round 1 | Who? | answer:: maybe",
                    "unreadable field 'answer' 'maybe'",
                ),
                (
                    "open | round 1 | Who? | hold:: someone x",
                    "unreadable field 'hold' 'someone x'",
                ),
                (
                    "answered | round 1 | Who? | hold:: claude x; answer:: accepted: y",
                    "contradictory fields 'hold' and 'status answered'",
                ),
                (
                    "open | round 1 | Who? | aside:: free-text: y",
                    "contradictory fields 'aside' and 'hold'",
                ),
                (
                    "answered | round 1 | Who? | aside:: accepted: y",
                    "contradictory fields 'aside' and 'hold'",
                ),
                (
                    "answered | round 1 | Who? | answer:: deferred: later",
                    "contradictory fields 'answer' and 'status answered'",
                ),
                (
                    "open | round 1 | Who? | proposal:: x; was:: y",
                    "contradictory fields 'proposal' and 'status open'",
                ),
                (
                    "withdrawn | round 1 | Who? | answer:: archived: x; note:: y",
                    "contradictory fields 'answer' and 'note'",
                ),
                (
                    "open | round 1 | Who? | answer:: free-text: x; commitments:: -One",
                    "contradictory fields 'answer' and 'status open'",
                ),
            ]
        ):
            with self.subTest(row=row):
                d = self.tmp / f"named-{i}"
                d.mkdir()
                ledger = self.tmp / f"named-{i}.md"
                ledger.write_text(
                    "# Interview ledger\n\n## Open-question register\n\n"
                    f"- Q1 | {row}\n",
                    encoding="utf-8",
                )
                rc, out = self.rp("import-ledger", "--ledger", str(ledger), d=d)
                self.assertNotEqual(rc, 0, out)
                self.assertIn(f"refused: {error}", out)

    def test_a_legacy_answered_row_keeps_its_confirmed_text(self):
        rows = [
            "- Q1 | answered | round 1 | Who? | free-text: mine; confirmed: A; b",
            "- Q2 | deferred | round 1 | When? | deferred; arbiter: USER-RESERVED; confirmed: C",
        ]
        ledger = self.tmp / "seed-ledger.md"
        ledger.write_text(
            "# Interview ledger\n\n## Open-question register\n\n"
            + "\n".join(rows)
            + "\n",
            encoding="utf-8",
        )
        rc, out = self.rp("import-ledger", "--ledger", str(ledger))
        self.assertEqual(rc, 0, out)
        qs = json.loads((self.dir / "questions.json").read_text(encoding="utf-8"))[
            "questions"
        ]
        self.assertEqual(qs[0]["terminal"]["text"], "mine; confirmed: A; b")
        self.assertEqual([q["commits"] for q in qs], [[], []])
        self.assertEqual(
            register_rows(self.export("ledger")),
            [
                "- Q1 | answered | round 1 | Who? | answer:: free-text: mine\\; "
                "confirmed: A\\; b",
                "- Q2 | deferred | round 1 | When? | answer:: deferred; note:: "
                "deferred\\; arbiter: USER-RESERVED\\; confirmed: C",
            ],
        )

    def test_a_set_aside_answer_round_trips_as_context(self):
        self.session([question("Q1")], [])
        self.apply(
            {
                "op": "record-terminal",
                "id": "Q1",
                "decision": "accept",
                "text": "keep it; short",
            }
        )
        self.apply({"op": "wait", "id": "Q1", "by": "user", "waitsOn": "your call"})
        rows = register_rows(self.export("ledger"))
        self.assertEqual(
            rows,
            [
                "- Q1 | open | round 1 | Question Q1? | hold:: user your call; "
                "note:: keep it\\; short; aside:: accepted: Recommended answer for Q1."
            ],
        )
        fresh = self.tmp / "fresh"
        fresh.mkdir()
        rc, out = self.rp(
            "import-ledger", "--ledger", str(self.export("ledger")), d=fresh
        )
        self.assertEqual(rc, 0, out)
        rc, out = self.rp("validate", d=fresh)
        self.assertEqual(rc, 0, out)
        self.assertEqual(register_rows(self.export("ledger", d=fresh)), rows)
        path = fresh / "questions.json"
        [q] = json.loads(path.read_text(encoding="utf-8"))["questions"]
        self.assertEqual(
            (q["terminal"]["decision"], q["terminal"]["text"]),
            ("accept", "keep it; short"),
        )
        self.assertIsNone(exporters.latest_decision(q, {}))
        self.apply(
            {"op": "record-terminal", "id": "Q1", "decision": "own", "text": "mine"},
            d=fresh,
        )
        [q] = json.loads(path.read_text(encoding="utf-8"))["questions"]
        self.assertEqual(exporters.latest_decision(q, {})["decision"], "own")

    def test_a_held_row_with_an_answer_and_an_aside_is_refused(self):
        ledger = self.tmp / "seed-ledger.md"
        ledger.write_text(
            "# Interview ledger\n\n## Open-question register\n\n"
            "- Q1 | open | round 1 | Where? | awaiting user:: x; answer: deferred; aside: deferred\n",
            encoding="utf-8",
        )
        rc, out = self.rp("import-ledger", "--ledger", str(ledger))
        self.assertNotEqual(rc, 0, out)
        self.assertIn("refused", out)

    def test_import_refuses_a_dir_with_questions(self):
        self.decided()
        ledger = self.export("ledger")
        rc, _ = self.rp("import-ledger", "--ledger", str(ledger))
        self.assertEqual(rc, 1)


class TestSupersededByPlan(SessionCase):
    """AC10: the non-terminal superseded-by-plan status round-trips through the page."""

    RES = "plan proposes: admin only; was: any enrolled user"
    ROW = "proposal:: admin only; was:: any enrolled user"
    FIELDS: ClassVar[dict[str, str | None]] = {
        "proposal": "admin only",
        "was": "any enrolled user",
        "note": None,
    }
    AFTER = "2999-01-01T00:00:00Z"

    def seed(self, res=RES):
        ledger = self.tmp / "seed-ledger.md"
        ledger.write_text(
            "# Interview ledger\n\n## Open-question register\n\n"
            "- Q1 | answered | round 1 | Who reads? | accepted: everyone\n"
            f"- Q2 | Superseded-By-Plan | round 1 | Who writes? | {res}\n",
            encoding="utf-8",
        )
        rc, out = self.rp("import-ledger", "--ledger", str(ledger))
        self.assertEqual(rc, 0, out)
        return json.loads((self.dir / "questions.json").read_text(encoding="utf-8"))

    def test_import_seeds_it_as_an_open_question(self):
        doc = self.seed()
        q2 = next(q for q in doc["questions"] if q["id"] == "Q2")
        self.assertNotIn("terminal", q2)
        self.assertNotIn("archived", q2)
        self.assertEqual(q2["history"][-1]["by"], "claude")
        self.assertIn(self.RES, q2["history"][-1]["text"])
        row = doc["meta"]["seededFrom"]["rows"]["Q2"]
        self.assertEqual(row["status"], "superseded-by-plan")
        rc, out = self.rp("validate")
        self.assertEqual(rc, 0, out)

    def test_settle_keeps_an_untouched_superseded_seed(self):
        seed = {"Q2": {"status": "superseded-by-plan", "resolution": self.RES}}
        q = question("Q2")
        self.assertEqual(
            exporters.settle(q, {}, [], seed),
            ("superseded-by-plan", self.FIELDS, "", False),
        )
        page = {"Q2": {"decision": "accept", "updatedAt": AT}}
        self.assertEqual(exporters.settle(q, page, [], seed)[0], "answered")

    def test_a_held_proposal_with_a_newline_or_was_round_trips(self):
        esc = exporters.esc_field
        for i, new in enumerate(["nl\nx", "x; was: y"]):
            with self.subTest(new=new):
                d = self.tmp / f"held-{i}"
                d.mkdir()
                head = "- Q1 | superseded-by-plan | round 1 | Which? | "
                row = (
                    f"{head}plan proposes: {esc(new)}; "
                    f"was: {esc(new + ' old')}; awaiting user:: bench"
                )
                ledger = self.tmp / f"held-{i}.md"
                ledger.write_text(
                    "# Interview ledger\n\n## Open-question register\n\n" + row + "\n",
                    encoding="utf-8",
                )
                rc, out = self.rp("import-ledger", "--ledger", str(ledger), d=d)
                self.assertEqual(rc, 0, out)
                first = self.export("ledger", d=d)
                self.assertEqual(
                    register_rows(first),
                    [
                        f"{head}hold:: user bench; proposal:: {esc(new)}; "
                        f"was:: {esc(new + ' old')}"
                    ],
                )
                rc, out = self.check("--ledger", first)
                self.assertIn("superseded=1", out)
                [q] = json.loads((d / "questions.json").read_text(encoding="utf-8"))[
                    "questions"
                ]
                self.assertEqual(q["recommendation"], new)

    def test_a_cleared_hold_keeps_the_escaped_proposal(self):
        esc = exporters.esc_field
        for i, new in enumerate(["nl\nx", "x; was: y", "a | b", " lead", "plain"]):
            with self.subTest(new=new):
                old = new + " old"
                d, fresh = self.tmp / f"cleared-{i}", self.tmp / f"cleared-re-{i}"
                d.mkdir()
                fresh.mkdir()
                ledger = self.tmp / f"cleared-{i}.md"
                ledger.write_text(
                    "# Interview ledger\n\n## Open-question register\n\n"
                    f"- Q1 | superseded-by-plan | round 1 | Which? | plan proposes: {esc(new)}; "
                    f"was: {esc(old)}; awaiting user:: bench\n",
                    encoding="utf-8",
                )
                rc, out = self.rp("import-ledger", "--ledger", str(ledger), d=d)
                self.assertEqual(rc, 0, out)
                ops = self.tmp / f"clear-{i}.json"
                ops.write_text(
                    json.dumps({"ops": [{"op": "wait", "id": "Q1", "clear": True}]}),
                    encoding="utf-8",
                )
                rc, out = self.rp("apply", "--file", str(ops), d=d)
                self.assertEqual(rc, 0, out)
                first = self.export("ledger", d=d)
                res = f"proposal:: {esc(new)}; was:: {esc(old)}"
                rows = [f"- Q1 | superseded-by-plan | round 1 | Which? | {res}"]
                self.assertEqual(register_rows(first), rows)
                rc, out = self.check("--ledger", first)
                self.assertIn("superseded=1", out)
                rc, out = self.rp("import-ledger", "--ledger", str(first), d=fresh)
                self.assertEqual(rc, 0, out)
                doc = json.loads((fresh / "questions.json").read_text(encoding="utf-8"))
                seed = doc["meta"]["seededFrom"]["rows"]["Q1"]
                self.assertEqual(exporters.seed_proposal(seed), (new, old))
                self.assertEqual(doc["questions"][0]["recommendation"], new)
                self.assertEqual(register_rows(self.export("ledger", d=fresh)), rows)

    def test_an_unreadable_escaped_proposal_is_refused(self):
        for i, res in enumerate(
            ["plan proposes:: x; y", "plan proposes:: x; was: y; z"]
        ):
            with self.subTest(res=res):
                d = self.tmp / f"bad-{i}"
                d.mkdir()
                ledger = self.tmp / f"bad-{i}.md"
                ledger.write_text(
                    "# Interview ledger\n\n## Open-question register\n\n"
                    f"- Q1 | superseded-by-plan | round 1 | Which? | {res}\n",
                    encoding="utf-8",
                )
                rc, out = self.rp("import-ledger", "--ledger", str(ledger), d=d)
                self.assertNotEqual(rc, 0, out)
                self.assertIn("refused", out)

    def test_a_cleared_hold_keeps_the_confirmed_commitments_with_the_proposal(self):
        ledger = self.tmp / "held.md"
        ledger.write_text(
            "# Interview ledger\n\n## Open-question register\n\n"
            "- Q1 | superseded-by-plan | round 1 | Which? | plan proposes: admin only; "
            "was: any enrolled user; awaiting user:: bench; confirmed: A\\; b; C\n",
            encoding="utf-8",
        )
        rc, out = self.rp("import-ledger", "--ledger", str(ledger))
        self.assertEqual(rc, 0, out)
        ops = self.tmp / "clear.json"
        ops.write_text(
            json.dumps({"ops": [{"op": "wait", "id": "Q1", "clear": True}]}),
            encoding="utf-8",
        )
        rc, out = self.rp("apply", "--file", str(ops))
        self.assertEqual(rc, 0, out)
        first = self.export("ledger")
        rows = [
            f"- Q1 | superseded-by-plan | round 1 | Which? | {self.ROW}; "
            "commitments:: +A\\; b; +C"
        ]
        self.assertEqual(register_rows(first), rows)
        rc, out = self.check("--ledger", first)
        self.assertIn("superseded=1", out)
        fresh = self.tmp / "fresh"
        fresh.mkdir()
        rc, out = self.rp("import-ledger", "--ledger", str(first), d=fresh)
        self.assertEqual(rc, 0, out)
        rc, out = self.rp("validate", d=fresh)
        self.assertEqual(rc, 0, out)
        doc = json.loads((fresh / "questions.json").read_text(encoding="utf-8"))
        [q] = doc["questions"]
        self.assertEqual(exporters.commitments(q, []), (["A; b", "C"], []))
        self.assertEqual(
            exporters.seed_proposal(doc["meta"]["seededFrom"]["rows"]["Q1"]),
            ("admin only", "any enrolled user"),
        )
        self.assertEqual(register_rows(self.export("ledger", d=fresh)), rows)
        ops.write_text(
            json.dumps(
                {"ops": [{"op": "record-terminal", "id": "Q1", "decision": "accept"}]}
            ),
            encoding="utf-8",
        )
        rc, out = self.rp("apply", "--file", str(ops), d=fresh)
        self.assertEqual(rc, 0, out)
        second = self.export("ledger", d=fresh)
        rows = [
            f"- Q1 | answered | round 1 | Which? | {self.ROW}; "
            "answer:: accepted: admin only; commitments:: +A\\; b; +C"
        ]
        self.assertEqual(register_rows(second), rows)
        again = self.tmp / "again"
        again.mkdir()
        rc, out = self.rp("import-ledger", "--ledger", str(second), d=again)
        self.assertEqual(rc, 0, out)
        [q] = json.loads((again / "questions.json").read_text(encoding="utf-8"))[
            "questions"
        ]
        self.assertEqual(exporters.commitments(q, []), (["A; b", "C"], []))
        self.assertEqual(register_rows(self.export("ledger", d=again)), rows)

    def test_ledger_leaves_it_unticked_and_the_gate_blocks(self):
        self.seed()
        ledger = self.export("ledger")
        text = ledger.read_text(encoding="utf-8")
        self.assertIn("- [x] Q1 ", text)
        self.assertIn("- [ ] Q2 ", text)
        self.assertIn(
            f"- Q2 | superseded-by-plan | round 1 | Who writes? | {self.ROW}", text
        )
        rc, out = self.check("--ledger", ledger)
        self.assertEqual(rc, 1, out)
        self.assertIn("superseded=1", out)
        self.assertIn("status=open", out)

    def test_a_cleared_user_hold_keeps_the_proposal(self):
        self.seed()
        ops = self.tmp / "ops.json"
        ops.write_text(
            json.dumps(
                {
                    "ops": [
                        {"op": "wait", "id": "Q2", "by": "user", "waitsOn": "x"},
                        {"op": "wait", "id": "Q2", "clear": True},
                    ]
                }
            ),
            encoding="utf-8",
        )
        rc, out = self.rp("apply", "--file", str(ops))
        self.assertEqual(rc, 0, out)
        text = self.export("ledger").read_text(encoding="utf-8")
        self.assertIn(
            f"- Q2 | superseded-by-plan | round 1 | Who writes? | {self.ROW}", text
        )

    def test_brief_tldr_counts_it(self):
        self.seed()
        text = self.export("brief").read_text(encoding="utf-8")
        tldr = text.split("### TLDR")[1].split("###")[0]
        self.assertIn("1 answered", tldr)
        self.assertIn(", 1 superseded-by-plan", tldr)

    def test_report_lists_it_as_a_loose_end(self):
        self.seed()
        text = self.export("report").read_text(encoding="utf-8")
        ends = text.split("<h2>Loose ends</h2>")[1].split("</ul>")[0]
        self.assertIn("Q2 (Q2) is superseded-by-plan", ends)
        self.assertNotIn("Q1 (Q1)", ends)

    def respond(self, events, d=None):
        d = d or self.dir
        responses, history = rebuild_responses(events)
        (d / "responses.json").write_text(
            json.dumps(
                {
                    "seq": len(events),
                    "events": events,
                    "responses": responses,
                    "history": history,
                }
            ),
            encoding="utf-8",
        )
        return register_rows(self.export("ledger", d=d))

    def reimport(self, events):
        """Answer the seeded page, export its ledger, and import that ledger into a fresh dir."""
        self.respond(events)
        fresh = Path(tempfile.mkdtemp(dir=self.tmp, prefix="fresh-"))
        ledger = self.export("ledger")
        rc, out = self.rp("import-ledger", "--ledger", str(ledger), d=fresh)
        self.assertEqual(rc, 0, out)
        return fresh

    def after(self, *args, **kw):
        return dict(event(*args, **kw), at=self.AFTER)

    def test_alt_was_after_a_reimported_defer_restores_the_prior_answer(self):
        self.seed()
        fresh = self.reimport([event(1, "Q2", "defer", text="ask later")])
        rows = self.respond([self.after(1, "Q2", "alt", alt="was")], d=fresh)
        self.assertEqual(
            rows[1],
            f"- Q2 | answered | round 1 | Who writes? | {self.ROW}; "
            "answer:: alt was: any enrolled user",
        )

    def test_accept_after_a_reimported_defer_reconfirms_the_proposal(self):
        self.seed()
        fresh = self.reimport([event(1, "Q2", "defer", text="ask later")])
        rows = self.respond([self.after(1, "Q2", "accept")], d=fresh)
        self.assertEqual(
            rows[1],
            f"- Q2 | answered | round 1 | Who writes? | {self.ROW}; "
            "answer:: accepted: admin only",
        )

    def test_defers_across_a_reimport_do_not_stack(self):
        self.seed()
        fresh = self.reimport([event(1, "Q2", "defer", text="ask later")])
        rows = self.respond([self.after(1, "Q2", "defer", text="again")], d=fresh)
        self.assertEqual(
            rows[1],
            f"- Q2 | superseded-by-plan | round 1 | Who writes? | {self.ROW}; "
            "answer:: deferred: again",
        )

    def test_import_seeds_the_proposal_and_the_prior_answer(self):
        doc = self.seed()
        q2 = next(q for q in doc["questions"] if q["id"] == "Q2")
        self.assertEqual(q2["recommendation"], "admin only")
        self.assertEqual(
            q2["alternatives"], [{"key": "was", "text": "any enrolled user"}]
        )

    def test_page_accept_reconfirms_the_proposal(self):
        self.seed()
        rows = self.respond([event(1, "Q2", "accept")])
        self.assertEqual(
            rows[1],
            f"- Q2 | answered | round 1 | Who writes? | {self.ROW}; "
            "answer:: accepted: admin only",
        )

    def test_page_accept_reconfirm_keeps_the_note(self):
        self.seed()
        rows = self.respond([event(1, "Q2", "accept", text="fine")])
        self.assertTrue(
            rows[1].endswith(f"{self.ROW}; answer:: accepted: admin only; note:: fine"),
            rows[1],
        )

    def test_a_page_answer_set_aside_by_a_cleared_hold_keeps_the_proposal(self):
        self.seed()
        self.respond([event(1, "Q2", "accept")])
        ops = self.tmp / "ops.json"
        ops.write_text(
            json.dumps(
                {
                    "ops": [
                        {"op": "wait", "id": "Q2", "by": "user", "waitsOn": "x"},
                        {"op": "wait", "id": "Q2", "clear": True},
                    ]
                }
            ),
            encoding="utf-8",
        )
        rc, out = self.rp("apply", "--file", str(ops))
        self.assertEqual(rc, 0, out)
        rows = register_rows(self.export("ledger"))
        self.assertEqual(
            rows[1], f"- Q2 | superseded-by-plan | round 1 | Who writes? | {self.ROW}"
        )

    def test_page_defer_keeps_it_superseded(self):
        seed = {"Q2": {"status": "superseded-by-plan", "resolution": self.RES}}
        q = question("Q2")
        page = {"Q2": {"decision": "defer", "text": "ask later", "updatedAt": AT}}
        self.assertEqual(
            exporters.settle(q, page, [], seed),
            (
                "superseded-by-plan",
                {**self.FIELDS, "answer": "deferred: ask later"},
                "ask later",
                False,
            ),
        )
        bare = {"Q2": {"decision": "defer", "updatedAt": AT}}
        self.assertEqual(
            exporters.settle(q, bare, [], seed),
            ("superseded-by-plan", {**self.FIELDS, "answer": "deferred"}, "", False),
        )

    def test_page_defer_leaves_the_ledger_row_superseded_and_the_gate_blocks(self):
        self.seed()
        rows = self.respond([event(1, "Q2", "defer", text="ask later")])
        self.assertIn("| superseded-by-plan | ", rows[1])
        self.assertTrue(
            rows[1].endswith(f"| {self.ROW}; answer:: deferred: ask later"), rows[1]
        )
        rc, out = self.check("--ledger", self.export("ledger"))
        self.assertEqual(rc, 1, out)
        self.assertIn("superseded=1", out)

    def test_proposes_matches_any_case(self):
        doc = self.seed(res="Plan Proposes: admin only; Was: any enrolled user")
        q2 = next(q for q in doc["questions"] if q["id"] == "Q2")
        self.assertEqual(q2["recommendation"], "admin only")
        self.assertEqual(
            q2["alternatives"], [{"key": "was", "text": "any enrolled user"}]
        )

    def test_page_alt_was_keeps_the_prior_answer(self):
        self.seed()
        rows = self.respond([event(1, "Q2", "alt", alt="was")])
        self.assertRegex(rows[1], r"^- Q2 \| answered \| .*alt was: any enrolled user$")

    def test_another_shape_keeps_its_confirmed_commitments(self):
        cases = [
            (
                "moot after the plan changed",
                ["A; b", "C"],
                "note:: moot after the plan changed; commitments:: +A\\; b; +C",
            ),
            ("moot; confirmed:: kept", [], "note:: moot\\; confirmed:: kept"),
            (
                "plan proposes: x",
                ["a; was: b", "WAS: c"],
                "note:: plan proposes: x; commitments:: +a\\; was: b; +WAS: c",
            ),
        ]
        for i, (res, commits, tail) in enumerate(cases):
            with self.subTest(res=res):
                d, fresh = self.tmp / f"other-{i}", self.tmp / f"other-re-{i}"
                d.mkdir()
                fresh.mkdir()
                seed = {"status": "superseded-by-plan", "round": 1, "resolution": res}
                q = question("Q1", title="Which?", alternatives=[], commits=commits)
                q["commitsConfirmed"] = [
                    {"index": k, "reason": "chat", "at": AT}
                    for k in range(len(commits))
                ]
                doc = {
                    "meta": {"seededFrom": {"at": AT, "rows": {"Q1": seed}}},
                    "rev": 1,
                    "questions": [q],
                }
                (d / "questions.json").write_text(json.dumps(doc), encoding="utf-8")
                first = self.export("ledger", d=d)
                rows = [f"- Q1 | superseded-by-plan | round 1 | Which? | {tail}"]
                self.assertEqual(register_rows(first), rows)
                rc, out = self.check("--ledger", first)
                self.assertIn("superseded=1", out)
                rc, out = self.rp("import-ledger", "--ledger", str(first), d=fresh)
                self.assertEqual(rc, 0, out)
                got = json.loads((fresh / "questions.json").read_text(encoding="utf-8"))
                self.assertEqual(
                    exporters.commitments(got["questions"][0], []), (commits, [])
                )
                self.assertEqual(
                    got["meta"]["seededFrom"]["rows"]["Q1"]["resolution"], res
                )
                self.assertEqual(register_rows(self.export("ledger", d=fresh)), rows)

    def test_a_resolution_of_another_shape_still_imports(self):
        doc = self.seed(res="moot after the plan changed")
        q2 = next(q for q in doc["questions"] if q["id"] == "Q2")
        self.assertNotIn("recommendation", q2)
        self.assertEqual(q2["alternatives"], [])
        rows = register_rows(self.export("ledger"))
        self.assertIn("| superseded-by-plan | ", rows[1])

    def test_a_page_answer_settles_it(self):
        self.seed()
        events = [event(1, "Q2", "own", text="Admin only, confirmed.")]
        responses, history = rebuild_responses(events)
        (self.dir / "responses.json").write_text(
            json.dumps(
                {
                    "seq": 1,
                    "events": events,
                    "responses": responses,
                    "history": history,
                }
            ),
            encoding="utf-8",
        )
        rows = register_rows(self.export("ledger"))
        self.assertRegex(
            rows[1], r"^- Q2 \| answered \| .*free-text: Admin only, confirmed\."
        )


CORPUS_CONFIRM = {
    "op": "confirm-commitments",
    "id": "Q1",
    "indices": [0, 2],
    "reason": "chat",
}
CORPUS_ACCEPT = {"op": "record-terminal", "id": "Q1", "decision": "accept"}
CORPUS_SEED = (
    "# Interview ledger\n\n## Open-question register\n\n"
    "- Q1 | superseded-by-plan | round 1 | Which store? | plan proposes: Postgres; was: SQLite\n"
)


def corpus_add(qid="Q1", commits=("One writer", "No network", "Third"), title=None):
    return {
        "op": "add",
        "question": {
            "id": qid,
            "short": qid,
            "title": title or f"Question {qid}?",
            "recommendation": f"Rec {qid}",
            "commits": list(commits),
            "alternatives": [
                {"key": "a", "text": "Alt a"},
                {"key": "b", "text": "Alt b"},
            ],
        },
    }


def corpus_wait(waits, by="claude"):
    return {"op": "wait", "id": "Q1", "waitsOn": waits, "by": by}


def corpus_cases():
    base = [corpus_add()]
    cases = {}
    for tag, waits in [
        ("nospace", "vendor;answer: x"),
        ("mixedcase", "vendor; Answer: x"),
        ("ff1b", "vendor\uff1banswer: x"),
        ("newline", "vendor;\nanswer: x"),
        ("twospace", "vendor;  answer: x"),
        ("tab-confirmed", "vendor;\tconfirmed:\tx"),
        ("exact-answer", "vendor; answer: x"),
        ("exact-confirmed", "vendor; confirmed: x"),
        ("trailing", "vendor; answer:"),
    ]:
        cases["w-" + tag] = (
            [*base, CORPUS_ACCEPT, CORPUS_CONFIRM, corpus_wait(waits)],
            None,
        )
    cases["title-delims"] = (
        [
            corpus_add(title="Pick; answer: A; confirmed: B?"),
            CORPUS_ACCEPT,
            corpus_wait("bench"),
        ],
        None,
    )
    own = {
        "op": "record-terminal",
        "id": "Q1",
        "decision": "own",
        "text": "yes; answer: no; confirmed: z",
    }
    cases["own-answer-delims"] = (
        [*base, own, CORPUS_CONFIRM, corpus_wait("bench")],
        None,
    )
    first = dict(CORPUS_CONFIRM, indices=[0])
    cases["commit-with-semicolon"] = (
        [
            corpus_add(commits=["Use Postgres; no Redis", "B"]),
            first,
            corpus_wait("bench"),
        ],
        None,
    )
    cases["commit-with-answer-delim"] = (
        [corpus_add(commits=["A; answer: B"]), first, corpus_wait("bench", "user")],
        None,
    )
    for by in ("claude", "user"):
        w = corpus_wait("bench", by)
        alt = {"op": "record-terminal", "id": "Q1", "decision": "alt", "alt": "b"}
        defer = {
            "op": "record-terminal",
            "id": "Q1",
            "decision": "defer",
            "text": "later",
        }
        cases[f"{by}-unans-noconf"] = ([*base, w], None)
        cases[f"{by}-unans-conf"] = ([*base, CORPUS_CONFIRM, w], None)
        cases[f"{by}-ans-noconf-before"] = ([*base, CORPUS_ACCEPT, w], None)
        cases[f"{by}-ans-conf-before"] = (
            [*base, CORPUS_ACCEPT, CORPUS_CONFIRM, w],
            None,
        )
        cases[f"{by}-ans-after"] = ([*base, CORPUS_CONFIRM, w, CORPUS_ACCEPT], None)
        cases[f"{by}-alt"] = ([*base, alt, w], None)
        cases[f"{by}-defer"] = ([*base, defer, w], None)
    for by in ("claude", "user"):
        w = corpus_wait("bench", by)
        cases[f"sup-{by}-hold"] = ([w], CORPUS_SEED)
        cases[f"sup-{by}-hold-accept"] = (
            [dict(CORPUS_ACCEPT), w],
            CORPUS_SEED,
        )
    for by in ("claude", "user"):
        for tag, waits in [
            ("newline", "vendor;\nanswer: pending"),
            ("tab-conf", "vendor;\tconfirmed:\tA"),
        ]:
            cases[f"unans-{by}-{tag}"] = (
                [corpus_add(commits=["C"]), corpus_wait(waits, by)],
                None,
            )
    add = corpus_add(commits=[])
    add["question"].update(waiting=True, waitsOn="vendor; answer: pending")
    cases["add-with-delim"] = ([add], None)
    return cases


def held_state(doc, resp):
    responses = resp.get("responses") or {}
    events = resp.get("events") or []
    seeds = ((doc.get("meta") or {}).get("seededFrom") or {}).get("rows") or {}
    out = {}
    for q in doc["questions"]:
        rec = exporters.latest_decision(q, responses) or {}
        aside = [
            x
            for x in (responses.get(q["id"]), q.get("terminal"))
            if x and x.get("updatedAt") and exporters.set_aside(q, x)
        ]
        aside = max(aside, key=lambda x: x["updatedAt"]) if aside and not rec else {}
        out[q["id"]] = {
            "waiting": bool(q.get("waiting")),
            "waitsOn": q.get("waitsOn"),
            "waitingBy": q.get("waitingBy"),
            "decision": rec.get("decision"),
            "alt": rec.get("alt") if rec.get("decision") == "alt" else None,
            "text": rec.get("text") or "",
            "said": exporters.decision_fields(q, rec)[0] if rec else None,
            "confirmed": exporters.commitments(q, events)[0],
            "aside": (
                aside.get("decision"),
                aside.get("alt") if aside.get("decision") == "alt" else None,
                aside.get("text") or "",
            )
            if aside
            else None,
            "proposal": exporters.seed_proposal(seeds.get(q["id"])),
        }
    return out


def load_state(d):
    doc = json.loads((d / "questions.json").read_text(encoding="utf-8"))
    path = d / "responses.json"
    resp = json.loads(path.read_text(encoding="utf-8")) if path.exists() else {}
    return held_state(doc, resp)


def resumed_state(d):
    doc = json.loads((d / "questions.json").read_text(encoding="utf-8"))
    path = d / "responses.json"
    resp = json.loads(path.read_text(encoding="utf-8")) if path.exists() else {}
    events = resp.get("events") or []
    seeds = ((doc.get("meta") or {}).get("seededFrom") or {}).get("rows") or {}
    rows = {r["q"]["id"]: r for r in exporters.register(doc, resp)}
    state = held_state(doc, resp)
    for q in doc["questions"]:
        r = rows[q["id"]]
        unsettled = (
            r["status"] in exporters.UNSETTLED
            and not q.get("waiting")
            and not (
                r["status"] == "open"
                and exporters.latest_decision(q, resp.get("responses") or {})
            )
        )
        state[q["id"]].update(
            commits=exporters.marked_commits(q, events),
            archived=(q.get("archived") or {}).get("why"),
            supersededBy=q.get("supersededBy"),
            seedText=exporters.seed_text(seeds.get(q["id"])) if unsettled else None,
            status=r["status"],
            reserved=r["reserved"],
            carries=r["carries"],
        )
    return state


class TestHeldRowCorpus(SessionCase):
    """Each corpus case: the ledger re-exports the same rows, the re-import holds the same state
    (a decision a user hold set aside counts on neither side), and clearing the hold on both
    sides still exports the same rows."""

    def apply_ops(self, ops, d):
        path = self.tmp / f"ops-{len(list(self.tmp.iterdir()))}.json"
        path.write_text(json.dumps({"ops": ops}), encoding="utf-8")
        rc, out = self.rp("apply", "--file", str(path), d=d)
        self.assertEqual(rc, 0, out)

    def roundtrip(self, ops, seed):
        if seed:
            ledger = self.tmp / "seed-ledger.md"
            ledger.write_text(seed, encoding="utf-8")
            rc, out = self.rp("import-ledger", "--ledger", str(ledger))
            self.assertEqual(rc, 0, out)
        self.apply_ops(ops, self.dir)
        first = self.export("ledger")
        rows = register_rows(first)
        self.assertEqual(len(rows), 1, rows)
        fresh = self.tmp / "fresh"
        fresh.mkdir()
        rc, out = self.rp("import-ledger", "--ledger", str(first), d=fresh)
        self.assertEqual(rc, 0, out)
        rc, out = self.rp("validate", d=fresh)
        self.assertEqual(rc, 0, out)
        self.assertEqual(register_rows(self.export("ledger", d=fresh)), rows)
        self.assertEqual(load_state(fresh), load_state(self.dir))
        for d in (self.dir, fresh):
            self.apply_ops([{"op": "wait", "id": "Q1", "clear": True}], d)
        self.assertEqual(
            register_rows(self.export("ledger", d=fresh)),
            register_rows(self.export("ledger")),
        )


def corpus_test(ops, seed):
    def test(self):
        self.roundtrip(ops, seed)

    return test


for _name, (_ops, _seed) in corpus_cases().items():
    setattr(
        TestHeldRowCorpus,
        "test_" + _name.replace("-", "_"),
        corpus_test(_ops, _seed),
    )


class TestHeldRowProperty(SessionCase):
    """Random held rows over every hold shape, plus never-held rows (open with confirmed
    commitments, answered and deferred, superseded-by-plan with a proposal or another
    resolution): export -> import -> export is identical, the imported state equals the original
    before and after the hold is cleared, no row spans lines, and check-open-questions.sh counts
    every row."""

    PIECES: ClassVar[list[str]] = [
        ";",
        ":",
        "|",
        "\\",
        "\n",
        "\t",
        "\r",
        " ",
        "  ",
        "; ",
        "answer:",
        " answer: ",
        "confirmed:",
        "; confirmed: ",
        "confirmed::",
        "; confirmed:: ",
        "plan proposes:",
        "was:",
        "note:",
        "waits on::",
        "\\n",
        "\\;",
        "\\u0041",
        "\u00e9",
        "\u65e5\u672c",
        "\u2028",
        "\u00a0",
        "\x0b",
        "x",
        "Postgres",
        "- Q9 | open",
    ]
    SHAPES: ClassVar[list[tuple[str, str | None, bool, bool]]] = [
        (by, decision, superseded, confirmed)
        for by in ("claude", "user")
        for decision in (None, "accept", "alt", "own", "defer")
        for superseded in (False, True)
        for confirmed in (False, True)
    ]
    EARLIER = "2026-09-23T10:00:00Z"
    LATER = "2026-09-25T10:00:00Z"

    def text(self, rnd, least=0):
        return "".join(rnd.choice(self.PIECES) for _ in range(rnd.randint(least, 6)))

    def proposal(self, rnd):
        """A proposal and prior answer: one a legacy superseded-by-plan row can carry (its
        resolution alone), or one only an escaped held row can (kept as structured fields)."""
        if rnd.random() < 0.5:
            new = self.text(rnd, 1) + rnd.choice(["\n", "; was: ", ";was:"])
            return new + self.text(rnd), self.text(rnd), True
        while True:
            new, old = (
                exporters.clean(self.text(rnd, 1)),
                exporters.clean(self.text(rnd)),
            )
            m = exporters.PROPOSES.match(f"plan proposes: {new}; was: {old}")
            if m and m.groups() == (new, old):
                return new, old, False

    def _build_held_entry(
        self,
        rnd: random.Random,
        qid: str,
        shape: tuple[str, str | None, bool, bool],
        rows: dict[str, Any],
    ) -> dict[str, Any]:
        by, decision, superseded, confirmed = shape
        commits = [f"{self.text(rnd)}; {self.text(rnd)}"]
        commits += [self.text(rnd) for _ in range(rnd.randint(0, 2))]
        q: dict[str, Any] = {
            "id": qid,
            "short": f"Short {qid}",
            "title": f"Question {qid}?",
            "round": 1,
            "recommendation": self.text(rnd, 1),
            "commits": commits,
            "alternatives": [
                {"key": "a", "text": self.text(rnd)},
                {"key": "b", "text": self.text(rnd)},
            ],
            "waiting": True,
            "waitsOn": self.text(rnd, 1),
            "history": [],
        }
        if confirmed:
            picks = rnd.sample(range(len(commits)), rnd.randint(1, len(commits)))
            q["commitsConfirmed"] = [
                {"index": k, "reason": "chat", "at": AT} for k in sorted(picks)
            ]
        if superseded:
            new, old, structured = self.proposal(rnd)
            q["recommendation"] = new
            q["alternatives"] = [{"key": "was", "text": old}]
            rows[qid] = {
                "status": "superseded-by-plan",
                "round": 1,
                "resolution": f"plan proposes: {new}; was: {old}",
            }
            if structured:
                rows[qid]["proposal"] = [new, old]
        if decision:
            alt = rnd.choice(q["alternatives"])["key"] if decision == "alt" else None
            q["terminal"] = {
                "decision": decision,
                "alt": alt,
                "text": self.text(rnd),
                "updatedAt": AT,
            }
        if by == "user":
            q["waitingBy"] = "user"
            if rnd.random() < 0.6:
                q["setAsideAt"] = rnd.choice([self.EARLIER, self.LATER])
        return q

    def _build_unheld_entry(
        self,
        rnd: random.Random,
        qid: str,
        shape: tuple[str | None, bool, bool],
        state: tuple[dict[str, Any], dict[str, Any]],
    ) -> dict[str, Any]:
        decision, superseded, confirmed = shape
        rows, expect = state
        q: dict[str, Any] = {
            "id": qid,
            "short": f"Short {qid}",
            "title": f"Question {qid}?",
            "round": 1,
            "recommendation": self.text(rnd, 1),
            "commits": [],
            "alternatives": [],
            "history": [],
        }
        if confirmed:
            q["commits"] = [f"{self.text(rnd)}; {self.text(rnd)}"]
            q["commits"] += [self.text(rnd) for _ in range(rnd.randint(0, 2))]
            picks = rnd.sample(
                range(len(q["commits"])), rnd.randint(1, len(q["commits"]))
            )
            q["commitsConfirmed"] = [
                {"index": k, "reason": "chat", "at": AT} for k in sorted(picks)
            ]
        if decision:
            q["alternatives"] = [
                {"key": "a", "text": self.text(rnd)},
                {"key": "b", "text": self.text(rnd)},
            ]
            q["terminal"] = {
                "decision": decision,
                "alt": "a" if decision == "alt" else None,
                "text": self.text(rnd),
                "updatedAt": AT,
            }
            if superseded:
                expect["loose"].add(qid)
        if superseded:
            new, old, structured = self.proposal(rnd)
            q["recommendation"] = new
            q["alternatives"] = [{"key": "was", "text": old}]
            rows[qid] = {
                "status": "superseded-by-plan",
                "round": 1,
                "resolution": f"plan proposes: {new}; was: {old}",
            }
            if structured:
                rows[qid]["proposal"] = [new, old]
        unticked = len(q.get("commitsConfirmed", [])) < len(q["commits"])
        if decision == "accept" and unticked:
            expect["open"] += 1
        elif decision in ("accept", "alt", "own"):
            expect["answered"] += 1
        elif decision == "defer" and not superseded:
            expect["deferred"] += 1
        else:
            expect["superseded" if superseded else "open"] += 1
        return q

    def build(self, seed):
        rnd = random.Random(seed)  # noqa: S311  # deterministic seeded PRNG for property test
        qs, rows = [], {}
        expect: dict[str, Any] = {
            "open": 0,
            "superseded": 0,
            "answered": 0,
            "deferred": 0,
            "loose": set(),
        }
        for i, shape in enumerate(self.SHAPES, 1):
            qid = f"Q{i}" if seed % 2 == 0 else f"H{i}"
            qs.append(self._build_held_entry(rnd, qid, shape, rows))
            expect["superseded" if shape[2] else "open"] += 1
        n = len(self.SHAPES)
        unheld = [
            (None, False, True),
            (None, True, False),
            (None, True, True),
            ("accept", False, True),
            ("alt", False, True),
            ("own", False, True),
            ("defer", False, True),
            ("accept", True, True),
            ("defer", True, True),
        ]
        for i, shape in enumerate(unheld, n + 1):
            qid = f"Q{i}" if seed % 2 == 0 else f"H{i}"
            qs.append(self._build_unheld_entry(rnd, qid, shape, (rows, expect)))
        for mark in ("", "", "; confirmed::", "; confirmed:: x"):
            qid = f"Q{len(qs) + 1}" if seed % 2 == 0 else f"H{len(qs) + 1}"
            commits = [self.text(rnd) for _ in range(rnd.randint(0, 3))]
            qs.append(
                {
                    "id": qid,
                    "short": f"Short {qid}",
                    "title": f"Question {qid}?",
                    "round": 1,
                    "commits": commits,
                    "commitsConfirmed": [
                        {"index": k, "reason": "chat", "at": AT}
                        for k in range(len(commits))
                        if rnd.random() < 0.7
                    ],
                    "alternatives": [],
                    "history": [],
                }
            )
            rows[qid] = {
                "status": "superseded-by-plan",
                "round": 1,
                "resolution": exporters.clean("moot " + self.text(rnd) + mark),
            }
            expect["superseded"] += 1
        meta = {"title": "Held rows"}
        if rows:
            meta["seededFrom"] = {"at": AT, "rows": rows}
        doc = {"meta": meta, "rev": 1, "groups": [], "questions": qs, "visuals": []}
        return doc, expect

    def ledger(self, d, name):
        path = self.tmp / name
        path.write_text(exporters.export_ledger(d), encoding="utf-8")
        return path

    def check_seed(self, seed):
        doc, expect = self.build(seed)
        orig = self.tmp / f"orig-{seed}"
        orig.mkdir()
        (orig / "questions.json").write_text(json.dumps(doc), encoding="utf-8")
        first = self.ledger(orig, f"first-{seed}.md")
        text = first.read_text(encoding="utf-8")
        for line in text.split("\n"):
            self.assertLessEqual(len(line.splitlines()), 1, f"seed {seed}: {line!r}")
        rows = register_rows(first)
        self.assertEqual(len(rows), len(doc["questions"]), f"seed {seed}")
        rc, out = self.check("--ledger", first)
        self.assertEqual(rc, 1, f"seed {seed}: {out}")
        self.assertIn(
            f"registered={len(rows)} open={expect['open']} "
            f"deferred={expect['deferred']} blocked=0 withdrawn=0 "
            f"answered={expect['answered']} superseded={expect['superseded']} ",
            out,
            f"seed {seed}",
        )
        fresh = self.tmp / f"fresh-{seed}"
        fresh.mkdir()
        rc, out = self.rp("import-ledger", "--ledger", str(first), d=fresh)
        self.assertEqual(rc, 0, f"seed {seed}: {out}")
        rc, out = self.rp("validate", d=fresh)
        self.assertEqual(rc, 0, f"seed {seed}: {out}")
        self.assertEqual(
            register_rows(self.ledger(fresh, f"second-{seed}.md")), rows, f"seed {seed}"
        )
        before, after = held_state(doc, {}), load_state(fresh)
        self.assertEqual(sorted(after), sorted(before), f"seed {seed}")
        for qid, state in before.items():
            if qid in expect["loose"]:
                self.assertEqual(
                    after[qid]["confirmed"], state["confirmed"], f"seed {seed} {qid}"
                )
            else:
                self.assertEqual(after[qid], state, f"seed {seed} {qid}")
        for d in (orig, fresh):
            path = d / "questions.json"
            data = json.loads(path.read_text(encoding="utf-8"))
            for q in data["questions"]:
                for key in ("waiting", "waitsOn", "waitingBy"):
                    q.pop(key, None)
            path.write_text(json.dumps(data), encoding="utf-8")
        cleared_ledger = self.ledger(orig, f"cleared-{seed}.md")
        cleared = register_rows(cleared_ledger)
        self.assertEqual(
            register_rows(self.ledger(fresh, f"cleared-re-{seed}.md")),
            cleared,
            f"seed {seed}",
        )
        again = self.tmp / f"again-{seed}"
        again.mkdir()
        rc, out = self.rp("import-ledger", "--ledger", str(cleared_ledger), d=again)
        self.assertEqual(rc, 0, f"seed {seed}: {out}")
        self.assertEqual(
            register_rows(self.ledger(again, f"again-{seed}.md")),
            cleared,
            f"seed {seed}",
        )
        want = {k: v["confirmed"] for k, v in load_state(orig).items()}
        got = {k: v["confirmed"] for k, v in load_state(again).items()}
        self.assertEqual(got, want, f"seed {seed}")

    def test_every_hold_shape_round_trips_losslessly(self):
        for seed in range(10):
            with self.subTest(seed=seed):
                self.check_seed(seed)


LEGACY = HERE / "tests" / "fixtures" / "ledger-legacy"
LEGACY_SHAPES = 36


def legacy_state(doc):
    seeds = ((doc.get("meta") or {}).get("seededFrom") or {}).get("rows") or {}
    state = {}
    for q in doc["questions"]:
        ticked = {c["index"] for c in q.get("commitsConfirmed") or []}
        term, arch = q.get("terminal"), q.get("archived")
        state[q["id"]] = {
            "title": q["title"],
            "round": q["round"],
            "commits": [
                {"text": c, "confirmed": i in ticked}
                for i, c in enumerate(q.get("commits") or [])
            ],
            "terminal": {
                "decision": term.get("decision"),
                "alt": term.get("alt"),
                "text": term.get("text"),
                "seeded": bool(term.get("seeded")),
            }
            if term
            else None,
            "recommendation": q.get("recommendation"),
            "alternatives": q.get("alternatives"),
            "archived": {"why": arch["why"], "seeded": bool(arch.get("seeded"))}
            if arch
            else None,
            "hold": {"waitsOn": q["waitsOn"], "by": q.get("waitingBy") or "claude"}
            if q.get("waiting")
            else None,
            "setAside": sorted(k for k in q if k.startswith("setAside")),
            "seed": seeds.get(q["id"]),
        }
    return state


class TestLegacyLedgerFixtures(SessionCase):
    """Every ledger grammar that shipped still imports. Each directory under
    tests/fixtures/ledger-legacy/ holds one row shape as a ledger (ledger.md) and the state its
    import leaves in questions.json (expected.json, from legacy_state); a newer grammar keeps
    every fixture importing to the same state unless a test names the change."""

    def test_every_legacy_ledger_imports_to_its_expected_state(self):
        shapes = sorted(p for p in LEGACY.iterdir() if p.is_dir())
        self.assertEqual(len(shapes), LEGACY_SHAPES)
        for shape in shapes:
            with self.subTest(shape=shape.name):
                d = self.tmp / shape.name
                d.mkdir()
                rc, out = self.rp(
                    "import-ledger", "--ledger", str(shape / "ledger.md"), d=d
                )
                self.assertEqual(rc, 0, out)
                rc, out = self.rp("validate", d=d)
                self.assertEqual(rc, 0, out)
                got = json.loads((d / "questions.json").read_text(encoding="utf-8"))
                want = json.loads((shape / "expected.json").read_text(encoding="utf-8"))
                self.assertEqual(legacy_state(got), want)

    def round_trip(self, shape):
        """Import a fixture, export its ledger, import that into an empty data dir and export
        again: per pass the state (legacy_state without the seeded bookkeeping), the ledger's
        register rows, the Brief and the report's resolution cells."""
        ledger, passes = LEGACY / shape / "ledger.md", []
        for step in ("legacy", "named"):
            d = self.tmp / f"{shape}-{step}"
            d.mkdir()
            rc, out = self.rp("import-ledger", "--ledger", str(ledger), d=d)
            self.assertEqual(rc, 0, out)
            rc, out = self.rp("validate", d=d)
            self.assertEqual(rc, 0, out)
            state = legacy_state(json.loads((d / "questions.json").read_text("utf-8")))
            for q in state.values():
                q.pop("seed")
                for key in ("terminal", "archived"):
                    if q[key]:
                        q[key].pop("seeded")
            ledger = self.tmp / f"{shape}-{step}-out" / "ledger.md"
            ledger.parent.mkdir()
            ledger.write_text(exporters.export_ledger(d), encoding="utf-8")
            cells = re.findall(r"<td>([^<]*)</td></tr>", exporters.export_report(d))
            passes.append(
                {
                    "state": state,
                    "rows": register_rows(ledger),
                    "brief": exporters.export_brief(d),
                    "display": [html.unescape(c) for c in cells],
                }
            )
        return passes

    def test_every_legacy_ledger_round_trips_through_the_named_grammar(self):
        for shape in sorted(p.name for p in LEGACY.iterdir() if p.is_dir()):
            with self.subTest(shape=shape):
                legacy, named = self.round_trip(shape)
                self.assertEqual(named, legacy)

    def test_a_hand_written_reconfirm_row_is_the_row_a_page_accept_writes(self):
        body = "admin\\; only"
        page_row = (
            f"- Q1 | answered | round 1 | Who writes? | proposal:: {body}; "
            f"was:: any enrolled user; answer:: accepted: {body}"
        )
        seeded = self.tmp / "seeded"
        seeded.mkdir()
        ledger = self.tmp / "seed-ledger.md"
        ledger.write_text(
            "# Interview ledger\n\n## Open-question register\n\n"
            f"- Q1 | superseded-by-plan | round 1 | Who writes? | proposal:: {body}; "
            "was:: any enrolled user\n",
            encoding="utf-8",
        )
        rc, out = self.rp("import-ledger", "--ledger", str(ledger), d=seeded)
        self.assertEqual(rc, 0, out)
        doc = json.loads((seeded / "questions.json").read_text(encoding="utf-8"))
        self.session(doc["questions"], [event(1, "Q1", "accept")], doc["meta"])
        rows = register_rows(self.export("ledger"))
        self.assertEqual(rows, [page_row])

        states, exported = [], []
        for name, text in (("page", rows[0]), ("hand", page_row)):
            d = self.tmp / name
            d.mkdir()
            written = self.tmp / f"{name}.md"
            written.write_text(
                f"# Interview ledger\n\n## Open-question register\n\n{text}\n",
                encoding="utf-8",
            )
            rc, out = self.rp("import-ledger", "--ledger", str(written), d=d)
            self.assertEqual(rc, 0, out)
            states.append(
                legacy_state(json.loads((d / "questions.json").read_text("utf-8")))
            )
            exported.append(register_rows(self.export("ledger", d=d)))
        self.assertEqual(states[0], states[1])
        q1 = states[1]["Q1"]
        self.assertEqual(q1["terminal"]["decision"], "accept")
        self.assertEqual(q1["recommendation"], "admin; only")
        self.assertEqual(
            q1["alternatives"], [{"key": "was", "text": "any enrolled user"}]
        )
        self.assertEqual(q1["round"], 1)
        self.assertEqual(exported, [[page_row], [page_row]])

    def test_a_plain_alt_answer_keeps_its_text_and_adds_no_alternative(self):
        _legacy, named = self.round_trip("answered-plain")
        self.assertEqual(
            named["rows"][1].split(" | ")[-1], "answer:: alt a; note:: only admins"
        )
        q2 = named["state"]["Q2"]
        self.assertEqual(q2["alternatives"], [])
        self.assertEqual(
            q2["terminal"],
            {"decision": "alt", "alt": "a", "text": "only admins"},
        )

    def test_a_seeded_deferral_keeps_the_plan_as_its_arbiter(self):
        for shape, n in (
            ("deferred-plain", "Q1"),
            ("older-settled-confirmed-tail", "Q3"),
        ):
            with self.subTest(shape=shape):
                for p in self.round_trip(shape):
                    deferred = p["brief"].split("### Deferred questions")[1]
                    line = next(
                        x for x in deferred.splitlines() if x.startswith(f"- {n}:")
                    )
                    self.assertTrue(
                        line.endswith(
                            "defer until the user revisits it; "
                            + exporters.ARBITER_PLAN
                        ),
                        line,
                    )

    def test_a_seeded_user_reserved_deferral_names_its_arbiter_once(self):
        for p in self.round_trip("deferred-plain"):
            deferred = p["brief"].split("### Deferred questions")[1]
            self.assertIn(
                "- Q2: Who writes?, defer until the user revisits it; "
                "**arbiter: USER-RESERVED**\n",
                deferred,
            )
            self.assertEqual(p["display"][1].count("USER-RESERVED"), 1)

    def test_an_older_confirmed_open_row_writes_its_commitments_once(self):
        legacy, named = self.round_trip("older-open-confirmed")
        for p in (legacy, named):
            self.assertEqual(
                p["rows"][0], "- Q1 | open | round 1 | Where? | commitments:: +One"
            )
            self.assertEqual(p["display"][0], "confirmed: One")

    def test_an_alternative_or_a_deferral_keeps_its_confirmed_commitments_in_view(self):
        for shape, i in (
            ("answered-confirmed-tail", 2),
            ("deferred-escaped-confirmed-tail", 0),
            ("held-answer-alt", 0),
        ):
            with self.subTest(shape=shape):
                for p in self.round_trip(shape):
                    self.assertRegex(p["display"][i], r"; confirmed: [^;]")


class TestResumedState(SessionCase):
    """Export then import into an empty data dir restores the question state (resumed_state), not
    only the row text: the issue's four losses, and every combination of seed, hold, decision and
    commitment set."""

    PROPOSED = "- Q1 | superseded-by-plan | round 1 | Who? | plan proposes: Postgres; was: SQLite\n"

    def seed(self, row):
        ledger = self.tmp / "seed-ledger.md"
        ledger.write_text(
            f"# Interview ledger\n\n## Open-question register\n\n{row}",
            encoding="utf-8",
        )
        rc, out = self.rp("import-ledger", "--ledger", str(ledger))
        self.assertEqual(rc, 0, out)
        return json.loads((self.dir / "questions.json").read_text(encoding="utf-8"))

    def reimport(self):
        fresh = self.tmp / "fresh"
        fresh.mkdir()
        rc, out = self.rp(
            "import-ledger", "--ledger", str(self.export("ledger")), d=fresh
        )
        self.assertEqual(rc, 0, out)
        rc, out = self.rp("validate", d=fresh)
        self.assertEqual(rc, 0, out)
        return fresh

    def round_trip(self):
        """The state before export, after checking the import restored all of it."""
        before = resumed_state(self.dir)
        self.assertEqual(resumed_state(self.reimport()), before)
        return before["Q1"]

    def test_a_unconfirmed_commitments_survive(self):
        q = question("Q1", title="Who?", commits=["One writer", "No network"])
        self.session(
            [q], [event(1, "Q1", "accept"), event(2, "Q1", "confirm", alt="0")]
        )
        got = self.round_trip()
        self.assertEqual(got["commits"], [(True, "One writer"), (False, "No network")])
        self.assertEqual(got["decision"], "accept")

    def test_b_an_open_seeded_row_keeps_commitments_confirmed_later(self):
        doc = self.seed("- Q1 | open | round 1 | Who? | leaning to Postgres\n")
        doc["questions"][0]["commits"] = ["One writer", "No network"]
        self.session(
            doc["questions"], [event(1, "Q1", "confirm", alt="0")], doc["meta"]
        )
        got = self.round_trip()
        self.assertEqual(got["commits"], [(True, "One writer"), (False, "No network")])
        self.assertEqual(got["seedText"], "leaning to Postgres")
        self.assertEqual(got["status"], "open")

    def test_c_an_accept_on_a_superseded_row_keeps_its_structure(self):
        doc = self.seed(self.PROPOSED)
        self.session(
            doc["questions"], [event(1, "Q1", "accept", text="fine")], doc["meta"]
        )
        got = self.round_trip()
        self.assertEqual((got["decision"], got["text"]), ("accept", "fine"))
        self.assertEqual(got["said"], "accepted: Postgres")
        self.assertEqual(got["proposal"], ("Postgres", "SQLite"))
        self.assertEqual(got["status"], "answered")

    def test_d_a_defer_on_a_superseded_row_survives(self):
        doc = self.seed(self.PROPOSED)
        events = [event(1, "Q1", "defer", text="after the pilot")]
        self.session(doc["questions"], events, doc["meta"])
        got = self.round_trip()
        self.assertEqual((got["decision"], got["text"]), ("defer", "after the pilot"))
        self.assertEqual(got["proposal"], ("Postgres", "SQLite"))
        self.assertEqual(got["status"], "superseded-by-plan")

    def test_a_held_seeded_deferral_keeps_the_plan_as_its_arbiter_once_the_hold_clears(
        self,
    ):
        doc = self.seed("- Q1 | deferred | round 1 | Who? | ask the DBA\n")
        doc["questions"][0].update(waiting=True, waitsOn="vendor")
        self.session(doc["questions"], [], doc["meta"])
        row = register_rows(self.export("ledger"))[0]
        self.assertTrue(
            row.endswith("hold:: claude vendor; answer:: deferred; note:: ask the DBA"),
            row,
        )
        fresh = self.reimport()
        path = fresh / "questions.json"
        held = json.loads(path.read_text(encoding="utf-8"))
        for q in held["questions"]:
            for key in ("waiting", "waitsOn"):
                q.pop(key)
        path.write_text(json.dumps(held), encoding="utf-8")
        got = resumed_state(fresh)["Q1"]
        self.assertEqual((got["status"], got["reserved"]), ("deferred", False))

    def test_a_held_seeded_text_survives_the_hold_on_an_open_or_superseded_row(self):
        doc = self.seed(
            "- Q1 | open | round 1 | Who? | leaning to Postgres\n"
            "- Q2 | superseded-by-plan | round 1 | When? | moot\n"
        )
        for q in doc["questions"]:
            q.update(waiting=True, waitsOn="vendor")
        self.session(doc["questions"], [], doc["meta"])
        rows = register_rows(self.export("ledger"))
        self.assertTrue(rows[0].startswith("- Q1 | open |"), rows[0])
        self.assertTrue(rows[1].startswith("- Q2 | superseded-by-plan |"), rows[1])
        fresh = json.loads((self.reimport() / "questions.json").read_text("utf-8"))
        seeded = fresh["meta"]["seededFrom"]["rows"]
        self.assertEqual(
            (seeded["Q1"]["status"], seeded["Q1"]["resolution"]),
            ("open", "leaning to Postgres"),
        )
        self.assertEqual(
            (seeded["Q2"]["status"], seeded["Q2"]["resolution"]),
            ("superseded-by-plan", "moot"),
        )

    def test_an_untouched_resumed_session_names_its_unconfirmed_commitment_as_a_risk(
        self,
    ):
        self.seed(
            "- Q1 | answered | round 1 | Who? | answer:: accepted: Rec.; "
            "commitments:: +One writer; -No network\n"
        )
        brief = exporters.export_brief(self.dir)
        self.assertIn(
            "- 1 commitment confirmed; 1 unconfirmed, carried as named risks", brief
        )
        self.assertNotIn("revisit if Q1", brief)
        self.assertIn("- Q1 confirmed so far: One writer\n", brief)
        self.assertIn("- risk: No network (unconfirmed); from Q1\n", brief)

    SEEDS: ClassVar[dict[str | None, dict[str, Any] | None]] = {
        None: None,
        "proposal": {
            "status": "superseded-by-plan",
            "resolution": "plan proposes: Post | gres; was: SQL; ite",
            "proposal": ["Post | gres", "SQL; ite"],
        },
        "superseded-text": {
            "status": "superseded-by-plan",
            "resolution": "moot; after | it",
        },
        "open-text": {"status": "open", "resolution": "leaning; to | Postgres"},
        "deferred": {"status": "deferred", "resolution": "ask; the DBA"},
        "reserved": {
            "status": "deferred",
            "resolution": "later; arbiter: USER-RESERVED",
        },
        "blocked": {"status": "blocked", "resolution": "waiting | on legal"},
    }
    HOLDS = (None, "claude", "user", "user-aside")
    DECISIONS = (
        None,
        *(
            (src, kind)
            for src in ("page", "terminal")
            for kind in ("accept", "alt", "own", "defer")
        ),
        ("terminal", "unlisted-alt"),
        ("withdraw", "archived"),
        ("withdraw", "superseded"),
    )
    COMMITS: ClassVar[list[str]] = ["One | writer; only", "No\tnetwork", "a\\;b"]
    TICKS: ClassVar[dict[str, tuple[int, ...]]] = {
        "none": (),
        "all": (0, 1, 2),
        "unconfirmed": (),
        "mixed": (0, 2),
    }
    TEXTS: ClassVar[dict[str, str]] = {
        "accept": "only v1; revisit",
        "alt": "with a | note",
        "unlisted-alt": "kept; note",
        "own": "Use A | B; not C",
        "defer": "after; the pilot",
    }
    EARLIER = "2026-09-23T10:00:00Z"
    LATER = "2026-09-25T10:00:00Z"

    def combinations(self):
        for seed, hold, decision, commits in (
            (s, h, d, c)
            for s in self.SEEDS
            for h in self.HOLDS
            for d in self.DECISIONS
            for c in self.TICKS
        ):
            if (
                decision
                and decision[0] == "withdraw"
                and (hold or seed in ("deferred", "reserved", "blocked"))
            ):
                continue
            yield seed, hold, decision, commits

    @staticmethod
    def held_loss(combo):
        """A combination whose state does not survive export and import once its hold clears,
        because the grammar has no field for it: a seeded blocked row (a held row's status reads
        open, so it comes back deferred), and the seed text of an open or superseded-by-plan row
        whose set-aside accept or alternative keeps its own note in note."""
        seed, hold, decision, _ = combo
        if seed == "blocked":
            return hold in ("claude", "user") and not decision
        return (
            seed in ("open-text", "superseded-text")
            and hold == "user-aside"
            and bool(decision)
            and decision[1] in ("accept", "alt", "unlisted-alt")
        )

    def _apply_combo_decision(
        self,
        q: dict[str, Any],
        qid: str,
        decision: tuple[str, str] | None,
        events: list[dict[str, Any]],
    ) -> None:
        src, kind = decision or (None, None)
        if src == "withdraw" and kind == "archived":
            q["archived"] = {"why": "Off; the | path", "at": AT}
        elif src == "withdraw":
            q["supersededBy"] = "Q1"
        elif kind:
            alt = {"alt": q["alternatives"][0]["key"], "unlisted-alt": "z"}.get(kind)
            if src == "page":
                events.append(
                    event(len(events) + 1, qid, kind, alt=alt, text=self.TEXTS[kind])
                )
            else:
                q["terminal"] = {
                    "decision": "alt" if alt else kind,
                    "alt": alt,
                    "text": self.TEXTS[kind],
                    "updatedAt": AT,
                }

    def build(self):
        qs, events, rows = [], [], {}
        for i, (seed, hold, decision, commits) in enumerate(self.combinations(), 1):
            qid = f"Q{i}"
            q = question(qid, commits=[] if commits == "none" else list(self.COMMITS))
            seed_row = self.SEEDS[seed] if seed else None
            if seed_row is not None:
                rows[qid] = dict(seed_row, round=1)
            if seed == "proposal":
                q["recommendation"] = "Post | gres"
                q["alternatives"] = [{"key": "was", "text": "SQL; ite"}]
            if seed in ("deferred", "reserved", "blocked") and seed_row is not None:
                q["terminal"] = {
                    "decision": "defer",
                    "alt": None,
                    "text": seed_row["resolution"],
                    "updatedAt": self.EARLIER,
                    "seeded": True,
                }
            for k in self.TICKS[commits]:
                events.append(event(len(events) + 1, qid, "confirm", alt=str(k)))
            self._apply_combo_decision(q, qid, decision, events)
            if hold:
                q.update(waiting=True, waitsOn="vendor; answer: x | y")
            if hold in ("user", "user-aside"):
                q["waitingBy"] = "user"
            if hold == "user-aside":
                q.update(setAsideAt=self.LATER, setAsideSeq=10**6)
            qs.append(q)
        return (
            qs,
            events,
            {"title": "Every combination", "seededFrom": {"at": AT, "rows": rows}},
        )

    def test_every_combination_round_trips_its_state(self):
        qs, events, meta = self.build()
        self.session(qs, events, meta)
        before = resumed_state(self.dir)
        self.assertEqual(
            {s["status"] for s in before.values()},
            {
                "open",
                "answered",
                "deferred",
                "blocked",
                "withdrawn",
                "superseded-by-plan",
            },
        )
        rows = register_rows(self.export("ledger"))
        fresh = self.reimport()
        after = resumed_state(fresh)
        combos = list(self.combinations())
        for i, combo in enumerate(combos, 1):
            qid = f"Q{i}"
            with self.subTest(qid=qid, combo=combo):
                self.assertEqual(after[qid], before[qid], rows[i - 1])
        self.assertEqual(len(after), len(combos))
        self.assertEqual(register_rows(self.export("ledger", d=fresh)), rows)
        for d in (self.dir, fresh):
            path = d / "questions.json"
            doc = json.loads(path.read_text(encoding="utf-8"))
            for q in doc["questions"]:
                for key in ("waiting", "waitsOn", "waitingBy"):
                    q.pop(key, None)
            path.write_text(json.dumps(doc), encoding="utf-8")
        before, after = resumed_state(self.dir), resumed_state(fresh)
        for i, combo in enumerate(combos, 1):
            with self.subTest(qid=f"Q{i}", combo=combo, cleared=True):
                lost = self.held_loss(combo)
                same = after[f"Q{i}"] == before[f"Q{i}"]
                self.assertNotEqual(
                    same, lost, "shrink held_loss" if same else rows[i - 1]
                )


class TestLedgerIgnoresConfirmsAgainstAnEarlierList(SessionCase):
    """A confirm event at or below the question's commitsSinceSeq was made against an earlier
    commitment list, so the ledger leaves that commitment unconfirmed and an import restores only
    the confirm made after the list changed."""

    def test_only_a_confirm_after_the_list_changed_is_exported_and_imported(self):
        q = question("Q1", title="Who?", commits=["A", "B"], commitsSinceSeq=5)
        old, new = (
            event(3, "Q1", "confirm", alt="0"),
            event(7, "Q1", "confirm", alt="1"),
        )
        self.session([q], [old, new])
        ledger = self.export("ledger")
        self.assertEqual(
            register_rows(ledger),
            ["- Q1 | open | round 1 | Who? | commitments:: -A; +B"],
        )
        fresh = self.tmp / "fresh"
        fresh.mkdir()
        rc, out = self.rp("import-ledger", "--ledger", str(ledger), d=fresh)
        self.assertEqual(rc, 0, out)
        got = json.loads((fresh / "questions.json").read_text(encoding="utf-8"))
        self.assertEqual(exporters.commitments(got["questions"][0], []), (["B"], ["A"]))


class TestUntickedCommitmentGate(SessionCase):
    """An accepted or hedged row with an unconfirmed commitment exports open, so the `lock` gate
    does not pass until each commitment is confirmed."""

    COMMITS: ClassVar[list[str]] = ["One writer only", "No network"]

    def one(self, events):
        self.session([question("Q1", commits=self.COMMITS)], events)

    def row(self):
        (row,) = register_rows(self.export("ledger"))
        return row

    def gate(self):
        return self.check("--ledger", self.export("ledger"))[0]

    def test_an_accept_with_an_unticked_commitment_is_open_and_blocks_the_gate(self):
        self.one([event(1, "Q1", "accept"), event(2, "Q1", "confirm", alt="0")])
        self.assertEqual(
            self.row(),
            "- Q1 | open | round 1 | Question Q1? | answer:: accepted: Recommended answer "
            "for Q1.; commitments:: +One writer only; -No network",
        )
        self.assertEqual(self.gate(), 1)

    def test_an_accept_with_every_commitment_ticked_is_answered(self):
        self.one(
            [
                event(1, "Q1", "accept"),
                event(2, "Q1", "confirm", alt="0"),
                event(3, "Q1", "confirm", alt="1"),
            ]
        )
        self.assertIn("| answered |", self.row())
        self.assertEqual(self.gate(), 0)

    def test_a_hedged_answer_with_an_unticked_commitment_is_open(self):
        self.one([event(1, "Q1", "hedged", text="only if cheap")])
        self.assertEqual(
            self.row(),
            "- Q1 | open | round 1 | Question Q1? | answer:: hedged: Recommended answer "
            "for Q1.; note:: only if cheap; commitments:: -One writer only; -No network",
        )
        self.assertEqual(self.gate(), 1)

    def test_an_own_answer_and_an_alternative_do_not_open_the_row(self):
        qs = [question(f"Q{i}", commits=["Part"]) for i in (1, 2)]
        self.session(
            qs, [event(1, "Q1", "own", text="Mine."), event(2, "Q2", "alt", alt="a")]
        )
        self.assertEqual(
            [r.split(" | ")[1] for r in register_rows(self.export("ledger"))],
            ["answered", "answered"],
        )

    def test_revised_commitments_reopen_an_accept_whose_earlier_confirms_no_longer_tick(
        self,
    ):
        self.one(
            [
                event(1, "Q1", "accept"),
                event(2, "Q1", "confirm", alt="0"),
                event(3, "Q1", "confirm", alt="1"),
            ]
        )
        self.assertEqual(self.gate(), 0)
        ops = self.tmp / "revise.json"
        ops.write_text(
            json.dumps(
                {
                    "ops": [
                        {
                            "op": "revise",
                            "id": "Q1",
                            "commits": ["Two writers", "Online"],
                            "force": True,
                        }
                    ]
                }
            ),
            encoding="utf-8",
        )
        rc, out = self.rp("apply", "--file", str(ops))
        self.assertEqual(rc, 0, out)
        self.assertEqual(
            self.row(),
            "- Q1 | open | round 1 | Question Q1? | answer:: accepted: Recommended answer "
            "for Q1.; commitments:: -Two writers; -Online",
        )
        self.assertEqual(self.gate(), 1)

    def test_the_open_row_round_trips_through_import_ledger(self):
        self.one(
            [
                event(1, "Q1", "hedged", text="only if cheap"),
                event(2, "Q1", "confirm", alt="1"),
            ]
        )
        ledger = self.export("ledger")
        rows = register_rows(ledger)
        self.assertIn("| open |", rows[0])
        fresh = self.tmp / "fresh"
        fresh.mkdir()
        rc, out = self.rp("import-ledger", "--ledger", str(ledger), d=fresh)
        self.assertEqual(rc, 0, out)
        rc, out = self.rp("validate", d=fresh)
        self.assertEqual(rc, 0, out)
        got = json.loads((fresh / "questions.json").read_text(encoding="utf-8"))
        (q,) = got["questions"]
        self.assertEqual(
            (q["terminal"]["decision"], q["terminal"]["text"]),
            ("hedged", "only if cheap"),
        )
        self.assertEqual(
            exporters.commitments(q, []), (["No network"], ["One writer only"])
        )
        self.assertEqual(register_rows(self.export("ledger", d=fresh)), rows)

    def test_an_open_row_with_an_answer_and_every_commitment_ticked_is_refused(self):
        bad = self.tmp / "bad.md"
        bad.write_text(
            "## Open-question register\n\n- Q1 | open | round 1 | Who? | answer:: "
            "accepted: Yes.; commitments:: +A\n",
            encoding="utf-8",
        )
        fresh = self.tmp / "fresh"
        fresh.mkdir()
        rc, out = self.rp("import-ledger", "--ledger", str(bad), d=fresh)
        self.assertNotEqual(rc, 0)
        self.assertIn("refused", out)

    def test_the_brief_names_the_open_row_and_keeps_its_risk(self):
        self.one([event(1, "Q1", "accept")])
        brief = self.export("brief").read_text(encoding="utf-8")
        self.assertIn("- 0 commitments confirmed; 2 unconfirmed", brief)
        self.assertIn("- Q1: decided, open until its commitments are confirmed", brief)
        self.assertIn("- risk: No network (unconfirmed); from Q1", brief)


class TestLedgerRoundCellsAndMerge(SessionCase):
    """Round cells survive import and export; export-ledger --ledger merges into a ledger's
    register, --diff prints what that would change, and sync-ledger rewrites only its rows."""

    def ledger(self, rows, prose=""):
        path = self.tmp / f"ledger-{len(list(self.tmp.iterdir()))}.md"
        path.write_text(
            "# Interview ledger\n\n## Open-question register\n\n"
            + prose
            + "\n".join(rows)
            + "\n\n### Deferred questions\n\n- none\n",
            encoding="utf-8",
        )
        return path

    def doc(self, d=None):
        return json.loads((d or self.dir).joinpath("questions.json").read_text("utf-8"))

    def test_a_labeled_round_cell_imports_as_its_round(self):
        ledger = self.ledger(
            [
                "- Q1 | open | round 5 (sweep S1 to S3) | One? |",
                "- Q2 | open | round 5 (sweep S12 to S14) | Two? |",
                "- Q3 | open | round 5 (sweep S7), resolved in step 2 | Three? |",
                "- Q4 | open | Round 5 (research) | Four? |",
                "- Q5 | open | 6 (design) | Five? |",
            ]
        )
        rc, out = self.rp("import-ledger", "--ledger", str(ledger))
        self.assertEqual(rc, 0, out)
        self.assertEqual([q["round"] for q in self.doc()["questions"]], [5, 5, 5, 5, 6])
        self.assertIn("warning: Q5 round cell '6 (design)'", out)
        self.assertEqual(out.count("warning:"), 1, out)
        rc, out = self.rp("validate")
        self.assertEqual(rc, 0, out)
        self.assertEqual(register_rows(self.export("ledger")), register_rows(ledger))

    def test_an_import_then_export_round_trips_byte_for_byte(self):
        self.decided()
        rows = register_rows(self.export("ledger"))
        labeled = [
            rows[0].replace("| round 1 |", "| round 1 (sweep S1 to S3) |", 1),
            rows[1].replace("| round 1 |", "| Round 1 (design) |", 1),
            *rows[2:],
        ]
        self.assertNotEqual(labeled, rows)
        fresh = self.tmp / "fresh"
        fresh.mkdir()
        rc, out = self.rp(
            "import-ledger", "--ledger", str(self.ledger(labeled)), d=fresh
        )
        self.assertEqual(rc, 0, out)
        rc, out = self.rp("validate", d=fresh)
        self.assertEqual(rc, 0, out)
        self.assertEqual(register_rows(self.export("ledger", d=fresh)), labeled)
        doc = self.doc(fresh)
        doc["questions"][0]["round"] = 2
        (fresh / "questions.json").write_text(json.dumps(doc), encoding="utf-8")
        self.assertIn("| round 2 |", register_rows(self.export("ledger", d=fresh))[0])

    def three_of_four(self, accepted=("Q1", "Q2", "Q4")):
        """Page questions Q1, Q2 and Q4, the named ones accepted; Q3 lives only in the ledger."""
        self.session(
            [question("Q1"), question("Q2"), question("Q4", round=2)],
            [event(n, qid, "accept") for n, qid in enumerate(accepted, start=1)],
        )

    def test_ledger_only_rows_and_titles_survive_the_export(self):
        self.three_of_four()
        only = "- Q3 | deferred | round 1 | Never posted? | deferred: to planning"
        ledger = self.ledger(
            [
                "- Q1 | open | round 1 | Who writes the ledger? |",
                "- Q2 | open | round 1 | Question Q2? |",
                only,
                "- Q4 | open | round 2 | Question Q4? |",
            ]
        )
        out = self.tmp / "merged.md"
        rc, text = self.rp("export-ledger", "--out", str(out), "--ledger", str(ledger))
        self.assertEqual(rc, 0, text)
        rows = register_rows(out)
        self.assertEqual(
            [r.split(" | ")[0] for r in rows], ["- Q1", "- Q2", "- Q3", "- Q4"]
        )
        self.assertEqual(rows[2], only)
        self.assertIn("| Who writes the ledger? |", rows[0])
        self.assertTrue(all(" | answered | " in r for r in rows if r != only), rows)
        self.assertIn("- Q3: Never posted?", out.read_text(encoding="utf-8"))
        rc, verdict = self.check("--ledger", out)
        self.assertEqual(rc, 0, verdict)

    def test_diff_lists_the_label_the_ledger_only_row_and_the_conflict(self):
        self.three_of_four(accepted=("Q1", "Q4"))
        ledger = self.ledger(
            [
                "- Q1 | open | round 1 (design) | Question Q1? |",
                "- Q2 | answered | round 1 | Question Q2? | free-text: settled in the ledger",
                "- Q3 | deferred | round 1 | Never posted? | deferred: to planning",
                "- Q4 | open | round 2 | Question Q4? |",
            ]
        )
        before = ledger.read_text(encoding="utf-8")
        rc, out = self.rp("export-ledger", "--diff", str(ledger))
        self.assertEqual(rc, 6, out)
        self.assertIn("Q1 round: kept 'round 1 (design)' (page: 'round 1')", out)
        self.assertIn("Q3: only in the ledger; kept", out)
        self.assertIn("Q2 status: conflict, kept the ledger's 'answered'", out)
        self.assertIn("Q1 status: 'open' -> 'answered'", out)
        self.assertEqual(ledger.read_text(encoding="utf-8"), before)
        merged = self.tmp / "merged.md"
        rc, out = self.rp(
            "export-ledger", "--out", str(merged), "--ledger", str(ledger)
        )
        self.assertEqual(rc, 6, out)
        self.assertIn("conflict", out)
        rows = register_rows(merged)
        self.assertIn("| round 1 (design) |", rows[0])
        self.assertEqual(
            rows[1],
            "- Q2 | answered | round 1 | Question Q2? | free-text: settled in the ledger",
        )
        self.assertEqual(
            rows[2], "- Q3 | deferred | round 1 | Never posted? | deferred: to planning"
        )

    def test_a_page_decision_since_the_ledger_row_is_not_a_conflict(self):
        self.three_of_four()
        ledger = self.ledger(
            [
                "- Q1 | deferred | round 1 | Question Q1? | deferred: later",
                "- Q2 | open | round 1 | Question Q2? |",
                "- Q3 | deferred | round 1 | Never posted? | deferred: to planning",
                "- Q4 | open | round 2 | Question Q4? |",
            ]
        )
        rc, out = self.rp("export-ledger", "--diff", str(ledger))
        self.assertEqual(rc, 6, out)
        self.assertIn("Q1 status: 'deferred' -> 'answered'", out)
        self.assertNotIn("conflict", out)

    def test_sync_ledger_after_apply_rewrites_only_the_register_rows(self):
        self.decided()
        ledger = self.tmp / "checklist.md"
        ledger.write_text(
            self.export("ledger")
            .read_text(encoding="utf-8")
            .replace(
                "## Open-question register\n\n",
                "## Open-question register\n\nRows are written by sync-ledger.\n\n",
            ),
            encoding="utf-8",
        )
        tree = ledger.read_text(encoding="utf-8").split("## Open-question register")[0]
        ops = self.tmp / "ops.json"
        ops.write_text(
            json.dumps(
                {
                    "ops": [
                        {
                            "op": "record-terminal",
                            "id": "Q3",
                            "decision": "defer",
                            "text": "later",
                        }
                    ]
                }
            ),
            encoding="utf-8",
        )
        rc, out = self.rp("apply", "--file", str(ops))
        self.assertEqual(rc, 0, out)
        rc, out = self.rp("sync-ledger", "--ledger", str(ledger))
        self.assertEqual(rc, 0, out)
        text = ledger.read_text(encoding="utf-8")
        self.assertEqual(register_rows(ledger), register_rows(self.export("ledger")))
        self.assertIn(" | deferred | ", register_rows(ledger)[2])
        self.assertIn("Rows are written by sync-ledger.\n\n- Q1 |", text)
        self.assertEqual(text.split("## Open-question register")[0], tree)
        rc, out = self.rp("export-ledger", "--diff", str(ledger))
        self.assertEqual(rc, 0, out)

    def test_a_ledger_answer_after_an_import_is_a_conflict_the_sync_keeps(self):
        seed = [
            "- Q1 | deferred | round 1 | Later? | deferred: to planning",
            "- Q2 | open | round 1 | Held? | hold:: user checking the tracker",
        ]
        rc, out = self.rp("import-ledger", "--ledger", str(self.ledger(seed)))
        self.assertEqual(rc, 0, out)
        answered = [
            "- Q1 | answered | round 1 | Later? | free-text: decided after all",
            "- Q2 | answered | round 1 | Held? | free-text: the tracker says yes",
        ]
        ledger = self.ledger(answered)
        rc, out = self.rp("export-ledger", "--diff", str(ledger))
        self.assertEqual(rc, 6, out)
        self.assertIn("Q1 status: conflict, kept the ledger's 'answered'", out)
        self.assertIn("Q2 status: conflict, kept the ledger's 'answered'", out)
        rc, out = self.rp("sync-ledger", "--ledger", str(ledger))
        self.assertEqual(rc, 6, out)
        self.assertEqual(register_rows(ledger), answered)

    REOPENED_Q1 = "- Q1 | open | round 1 | Question Q1? | reopened:: round 2"

    def reopened_q1(self):
        """Q1, Q2 and Q4 accepted on the page and exported, then Q1 reopened for round 2."""
        self.three_of_four()
        ledger = self.tmp / "checklist.md"
        ledger.write_bytes(self.export("ledger").read_bytes())
        fact = self.tmp / "fact.txt"
        fact.write_text("the tracker says otherwise (user, round 2)", encoding="utf-8")
        _rc, out = self.rp(
            "reopen",
            "--ledger",
            str(ledger),
            "Q1",
            "--round",
            "2",
            "--fact-file",
            str(fact),
        )
        self.assertEqual(register_rows(ledger)[0], self.REOPENED_Q1, out)
        return ledger

    def answer_q1_again(self, kind, alt=None, at=AT, round_2_at=None):
        """The page's Q1 answered again by `kind` at `at`; round 2 posted at `round_2_at`."""
        doc = self.doc()
        events = [
            event(n, qid, "accept") for n, qid in enumerate(("Q1", "Q2", "Q4"), start=1)
        ]
        self.session(
            doc["questions"], [*events, {**event(4, "Q1", kind, alt=alt), "at": at}]
        )
        if round_2_at:
            doc = self.doc()
            restate = {
                "text": "Q1 asked again.",
                "decided": ["Q2", "Q4"],
                "open": ["Q1"],
            }
            doc["rounds"] = [
                {"round": 2, "stage": "interview", "at": round_2_at, "restate": restate}
            ]
            (self.dir / "questions.json").write_text(json.dumps(doc), encoding="utf-8")

    def test_a_reopened_page_answer_stays_open_through_sync(self):
        ledger = self.reopened_q1()
        rc, out = self.rp("sync-ledger", "--ledger", str(ledger))
        self.assertEqual(rc, 0, out)
        self.assertEqual(
            register_rows(ledger)[0],
            self.REOPENED_Q1,
            "sync restored the reopened answer",
        )
        rc, out = self.rp("export-ledger", "--diff", str(ledger))
        self.assertIn("Q1 status: kept the ledger's reopened 'open'", out)
        self.assertNotIn("conflict", out)

    def test_a_different_page_answer_after_a_reopen_wins_the_sync(self):
        ledger = self.reopened_q1()
        self.answer_q1_again("alt", alt="a")
        rc, out = self.rp("sync-ledger", "--ledger", str(ledger))
        self.assertEqual(rc, 0, out)
        row = register_rows(ledger)[0]
        self.assertTrue(row.startswith("- Q1 | answered | "), row)
        self.assertIn("Alt a of Q1", row)
        self.assertTrue(row.endswith("reopened:: round 2"), row)

    def test_the_same_page_answer_given_after_the_reopen_round_posts_wins_the_sync(
        self,
    ):
        ledger = self.reopened_q1()
        self.answer_q1_again(
            "accept", at="2026-09-24T12:00:00Z", round_2_at="2026-09-24T11:00:00Z"
        )
        rc, out = self.rp("sync-ledger", "--ledger", str(ledger))
        self.assertEqual(rc, 0, out)
        row = register_rows(ledger)[0]
        self.assertTrue(row.startswith("- Q1 | answered | "), row)

    def test_sync_ledger_into_an_empty_register_keeps_its_prose_apart(self):
        self.decided()
        ledger = self.tmp / "empty.md"
        ledger.write_text(
            "# Interview ledger\n\n## Open-question register\n\n"
            "Rows are written by sync-ledger.\n",
            encoding="utf-8",
        )
        rc, out = self.rp("sync-ledger", "--ledger", str(ledger))
        self.assertEqual(rc, 0, out)
        rows = register_rows(self.export("ledger"))
        self.assertEqual(register_rows(ledger), rows)
        self.assertTrue(
            ledger.read_text(encoding="utf-8").endswith(
                f"{rows[-1]}\n\nRows are written by sync-ledger.\n"
            )
        )

    def test_sync_ledger_keeps_crlf_line_endings(self):
        self.decided()
        ledger = self.tmp / "crlf.md"
        text = self.export("ledger").read_text(encoding="utf-8")
        ledger.write_bytes(text.replace("\n", "\r\n").encode("utf-8"))
        rc, out = self.rp("sync-ledger", "--ledger", str(ledger))
        self.assertEqual(rc, 0, out)
        data = ledger.read_bytes()
        self.assertEqual(data, text.replace("\n", "\r\n").encode("utf-8"))

    def test_sync_ledger_refuses_two_registers(self):
        self.decided()
        ledger = self.ledger(["- Q1 | open | round 1 | Question Q1? |"])
        ledger.write_text(
            ledger.read_text(encoding="utf-8") + "\n## Open-question register\n",
            encoding="utf-8",
        )
        rc, out = self.rp("sync-ledger", "--ledger", str(ledger))
        self.assertNotEqual(rc, 0, out)
        self.assertIn("2 open-question register headings", out)


class TestRegisterTags(SessionCase):
    """The five register tags form a tail after the answer that import keeps and export writes
    back unchanged, so a page session never drops one."""

    ROWS: ClassVar[list[str]] = [
        "- Q1 | answered | round 1 | Who writes? | free-text: staff; then contractors; "
        "kind:: discovery; problem:: P1",
        "- Q2 | answered | round 1 | Which store? | answer:: accepted: Postgres; "
        "note:: per review; depends:: Q1",
        "- Q3 | open | round 2 | Which cache? | depends:: Q2; reopened:: round 3",
        "- Q4 | answered | round 2 | Which queue? | accepted: SQS; depends:: Q3; recheck:: Q3",
        "- Q5 | answered | round 3 | Which dir? | answer:: free-text: C:\\\\; depends:: Q1",
        "- Q6 | open | round 3 | Which log? | [J1] kind:: discovery; problem:: P1",
    ]
    LEDGER = (
        "# Interview ledger\n\n## Problems\n\n"
        "- P1 | Staff cannot find the queue | agreed\n\n"
        "## Open-question register\n\n"
        + "\n".join(ROWS)
        + "\n\n### Deferred questions\n\n- none\n\n## Reopened answers\n\n"
        "- Q3 | round 3 | was: accepted: Redis | fact: the host has no Redis (ops.md:12)\n"
    )

    NAMED: ClassVar[dict[str, str]] = {
        ROWS[
            0
        ]: "- Q1 | answered | round 1 | Who writes? | answer:: free-text: staff\\; then "
        "contractors; kind:: discovery; problem:: P1",
        ROWS[3]: "- Q4 | answered | round 2 | Which queue? | answer:: accepted: SQS; "
        "depends:: Q3; recheck:: Q3",
    }

    def exported(self, text):
        for plain, named in self.NAMED.items():
            text = text.replace(plain, named)
        return text

    def imported(self, text=None, name="fresh"):
        ledger = self.tmp / f"{name}.md"
        ledger.write_bytes((text or self.LEDGER).encode("utf-8"))
        fresh = self.tmp / name
        fresh.mkdir()
        rc, out = self.rp("import-ledger", "--ledger", str(ledger), d=fresh)
        self.assertEqual(rc, 0, out)
        return ledger, fresh

    def test_split_tags_peels_only_a_tail_of_whole_tags(self):
        cases = {
            "free-text: a; b; depends:: Q1, Q2": (
                "free-text: a; b",
                "depends:: Q1, Q2",
            ),
            "kind:: discovery": ("", "kind:: discovery"),
            "[J1] reopened:: round 3": ("[J1]", "reopened:: round 3"),
            "answer:: x\\\\; recheck:: Q4": ("answer:: x\\\\", "recheck:: Q4"),
            "answer:: x\\; recheck:: Q4": ("answer:: x\\; recheck:: Q4", ""),
            "free-text: kind:: other": ("free-text: kind:: other", ""),
            "depends on Q1": ("depends on Q1", ""),
        }
        for res, want in cases.items():
            with self.subTest(res=res):
                self.assertEqual(exporters.split_tags(res), want)
                self.assertEqual(exporters.join_tags(*want), res)
        stale = exporters.drop_stale("accepted: x; depends:: Q1; stale:: C2")
        self.assertEqual(exporters.split_tags(stale), ("accepted: x", "depends:: Q1"))

    PARITY: ClassVar[list[str]] = [
        "accepted: x; kind:: discovery",
        "accepted: x; recheck:: Q1",
        "recheck:: Q1",
        "[J1] depends:: Q1, Q2",
        "answer:: a\\; recheck:: Q1",
        "answer:: a\\\\; recheck:: Q1; stale:: C1",
        "accepted: x; problem:: P0",
        "accepted: x; depends:: Q1,Q2",
        "accepted: x; reopened:: round 2; recheck:: Q3",
        "kind:: decision",
        "problem:: P3; recheck:: Q2, Q4",
    ]

    def test_the_tag_grammar_matches_the_gate(self):
        rows, rechecks, empty = [], 0, set()
        for n, res in enumerate(self.PARITY, start=1):
            rows.append(f"- Q{n} | answered | round 1 | Row {n}? | {res}")
            body, tail = exporters.split_tags(exporters.drop_stale(res))
            rechecks += "recheck" in exporters.parse_tags(tail, f"Q{n}", "the test")
            if tail and not exporters.split_lead(body)[1]:
                empty.add(f"Q{n}")
        self.assertEqual((rechecks, empty), (5, {"Q3", "Q4", "Q11"}))
        ledger = self.tmp / "parity.md"
        ledger.write_bytes(
            (
                "# Interview ledger\n\n## Open-question register\n\n"
                + "\n".join(rows)
                + "\n"
            ).encode()
        )
        _, out = self.check("--ledger", ledger, "--procedure")
        self.assertIn(f" recheck={rechecks} ", out)
        named = set(re.findall(r"(Q\d+): answered row has an empty resolution", out))
        self.assertEqual(named, empty)

    def test_the_gate_settles_exactly_the_settled_statuses(self):
        settled = set()
        for status in (*exporters.SETTLED, *exporters.UNSETTLED, "discussing"):
            ledger = self.tmp / f"status-{status}.md"
            ledger.write_bytes(
                (
                    "# Interview ledger\n\n## Open-question register\n\n"
                    f"- Q1 | {status} | round 1 | One? | an answer\n"
                ).encode()
            )
            rc, out = self.check("--ledger", ledger)
            self.assertIn(rc, (0, 1), out)
            if rc == 0:
                settled.add(status)
        self.assertEqual(settled, set(exporters.SETTLED))

    def test_the_gate_skips_the_entry_reopen_writes(self):
        text = (
            "# Interview ledger\n\n## Open-question register\n\n"
            "- Q1 | answered | round 1 | One? | three tries\n"
        )
        new, _ = exporters.reopen_row(
            text, "Q1", 3, "the lookup | found otherwise", "the test"
        )
        self.assertEqual(
            exporters.reopened_entries(new),
            [("Q1", 3, "three tries", "the lookup / found otherwise")],
        )
        ledger = self.tmp / "reopened.md"
        ledger.write_bytes(new.encode())
        rc, out = self.check("--ledger", ledger)
        self.assertEqual(rc, 1, out)

    def test_a_repeated_tag_is_refused_naming_its_row(self):
        with self.assertRaises(SystemExit) as raised:
            exporters.parse_tags("depends:: Q1; depends:: Q2", "Q7", "the ledger")
        self.assertIn("Q7: tag 'depends::' repeated", str(raised.exception))

    def test_import_keeps_each_tail_beside_the_answer(self):
        _, fresh = self.imported()
        doc = json.loads((fresh / "questions.json").read_text(encoding="utf-8"))
        tags = doc["meta"]["seededFrom"]["tags"]
        self.assertEqual(tags["Q1"], "kind:: discovery; problem:: P1")
        self.assertEqual(tags["J1"], "kind:: discovery; problem:: P1")
        self.assertEqual(tags["Q4"], "depends:: Q3; recheck:: Q3")
        q1 = next(q for q in doc["questions"] if q["id"] == "Q1")
        self.assertEqual(q1["terminal"]["text"], "staff; then contractors")
        rc, out = self.rp("validate", d=fresh)
        self.assertEqual(rc, 0, out)

    def test_an_import_then_export_writes_every_tag_back_byte_for_byte(self):
        _, fresh = self.imported()
        rows = register_rows(self.export("ledger", d=fresh))
        self.assertEqual(rows, [self.NAMED.get(r, r) for r in self.ROWS])
        _again, fresh = self.imported(
            "\n".join(["## Open-question register", *rows]), "again"
        )
        self.assertEqual(register_rows(self.export("ledger", d=fresh)), rows)

    def test_an_import_then_sync_leaves_the_register_and_reopened_answers_byte_identical(
        self,
    ):
        ledger, fresh = self.imported()
        rc, out = self.rp("sync-ledger", "--ledger", str(ledger), d=fresh)
        self.assertEqual(rc, 0, out)
        synced = self.exported(self.LEDGER)
        self.assertEqual(ledger.read_bytes(), synced.encode("utf-8"))
        ledger, fresh = self.imported(synced, "again")
        rc, out = self.rp("sync-ledger", "--ledger", str(ledger), d=fresh)
        self.assertEqual(rc, 0, out)
        self.assertEqual(ledger.read_bytes(), synced.encode("utf-8"))

    def test_a_merge_keeps_the_ledgers_newer_tail(self):
        ledger, fresh = self.imported(self.exported(self.LEDGER))
        newer = self.exported(self.LEDGER).replace("; recheck:: Q3", "")
        ledger.write_bytes(newer.encode("utf-8"))
        rc, out = self.rp("sync-ledger", "--ledger", str(ledger), d=fresh)
        self.assertEqual(rc, 0, out)
        self.assertEqual(ledger.read_bytes(), newer.encode("utf-8"))

    def test_export_ledger_keeps_the_problems_and_reopened_answers_sections(self):
        ledger, fresh = self.imported()
        out = self.tmp / "exported.md"
        rc, text = self.rp(
            "export-ledger", "--ledger", str(ledger), "--out", str(out), d=fresh
        )
        self.assertEqual(rc, 0, text)
        exported = out.read_text(encoding="utf-8")
        want = self.exported(self.LEDGER).split("## Problems")[1]
        self.assertTrue(exported.endswith("## Problems" + want), exported)
        self.assertEqual(exported.count("## Reopened answers"), 1)
        again = self.tmp / "again.md"
        rc, text = self.rp(
            "export-ledger", "--ledger", str(out), "--out", str(again), d=fresh
        )
        self.assertEqual(rc, 0, text)
        self.assertEqual(again.read_bytes(), out.read_bytes())

    def test_export_import_export_is_a_fixed_point(self):
        _, fresh = self.imported()
        first = self.export("ledger", d=fresh).read_bytes()
        again = self.tmp / "again"
        again.mkdir()
        (again / "fresh.md").write_bytes(first)
        second = again / "data"
        second.mkdir()
        rc, out = self.rp(
            "import-ledger", "--ledger", str(again / "fresh.md"), d=second
        )
        self.assertEqual(rc, 0, out)
        self.assertEqual(self.export("ledger", d=second).read_bytes(), first)

    def test_a_plain_answers_words_survive_the_named_form(self):
        _, fresh = self.imported()
        exported = self.export("ledger", d=fresh)
        _, again = self.imported(exported.read_text(encoding="utf-8"), "again")
        doc = json.loads((again / "questions.json").read_text(encoding="utf-8"))
        q1 = next(q for q in doc["questions"] if q["id"] == "Q1")
        self.assertEqual(q1["terminal"]["text"], "staff; then contractors")
        q5 = next(q for q in doc["questions"] if q["id"] == "Q5")
        self.assertEqual(q5["terminal"]["text"], "C:\\")

    def test_supersede_and_restore_keep_the_tail_on_a_named_row(self):
        text = "## Open-question register\n\n" + self.ROWS[1] + "\n"
        superseded = exporters.supersede_row(text, "Q2", "SQLite", "the ledger")
        self.assertTrue(superseded.endswith("; depends:: Q1\n"), superseded)
        self.assertIn("| superseded-by-plan |", superseded)
        restored = exporters.resolve_row(
            superseded, "Q2", "restore", None, "the ledger"
        )
        self.assertEqual(restored, text)

    def test_the_brief_reads_a_ledger_only_row_without_its_tags(self):
        self.session([question("Q1")], [event(1, "Q1", "accept")])
        text = (
            "# Interview ledger\n\n## Open-question register\n\n"
            "- Q1 | open | round 1 | Question Q1? |\n"
            "- Q2 | answered | round 1 | Which cache? | answer:: accepted: Redis; depends:: Q1\n"
        )
        brief = exporters.export_brief(self.dir, text)
        self.assertIn("- Q2 Which cache?: accepted: Redis\n", brief)
        self.assertNotIn("depends::", brief)

    def test_a_recap_reads_the_answer_without_its_tags(self):
        rows = [
            {
                "n": "Q2",
                "status": "answered",
                "title": "Which store?",
                "resolution": "answer:: accepted: Postgres; depends:: Q1",
            },
            {
                "n": "Q3",
                "status": "answered",
                "title": "Which queue?",
                "resolution": "accepted: SQS; recheck:: Q3",
            },
        ]
        self.assertEqual(exporters.recap_answer(rows[0]), "accepted: Postgres")
        self.assertEqual(exporters.recap_answer(rows[1]), "accepted: SQS")


class TestNeverAssigned(SessionCase):
    """export-ledger and sync-ledger declare ids nothing ever held, and only those."""

    HEAD = "# Interview ledger\n\n## Open-question register\n\n"

    def ledger(self, rows, name="ledger.md"):
        path = self.tmp / name
        path.write_bytes((self.HEAD + rows + "\n## Notes\n\nkept\n").encode("utf-8"))
        return path

    def drop_question(self, qid):
        path = self.dir / "questions.json"
        doc = json.loads(path.read_text(encoding="utf-8"))
        doc["questions"] = [q for q in doc["questions"] if q["id"] != qid]
        path.write_text(json.dumps(doc), encoding="utf-8")

    def test_without_a_ledger_ids_the_page_never_held_are_declared(self):
        self.session([question("Q1"), question("Q4"), question("Q600")], [])
        lines = [
            x
            for x in self.export("ledger").read_text(encoding="utf-8").splitlines()
            if x.startswith(("- Q", "- gap"))
        ]
        self.assertEqual(
            [x.split(" | ")[0] for x in lines if " | " in x],
            ["- Q1", "- gap", "- Q4", "- gap", "- Q600"],
        )
        self.assertIn("- gap | Q2-Q3 | never assigned", lines)
        self.assertIn("- gap | Q5-Q599 | never assigned", lines)

    def test_a_second_export_and_a_second_sync_add_nothing(self):
        self.session([question("Q1"), question("Q5")], [])
        ledger = self.ledger("- Q1 | open | round 1 | Question Q1? |\n")
        rc, out = self.rp("sync-ledger", "--ledger", str(ledger))
        self.assertEqual(rc, 0, out)
        once = ledger.read_bytes()
        self.assertIn(
            b"- Q1 | open | round 1 | Question Q1? |\n- gap | Q2-Q4 | never assigned\n",
            once,
        )
        rc, out = self.rp("sync-ledger", "--ledger", str(ledger))
        self.assertEqual(rc, 0, out)
        self.assertEqual(ledger.read_bytes(), once)
        first = self.tmp / "first.md"
        rc, out = self.rp("export-ledger", "--ledger", str(ledger), "--out", str(first))
        self.assertEqual(rc, 0, out)
        second = self.tmp / "second.md"
        rc, out = self.rp("export-ledger", "--ledger", str(first), "--out", str(second))
        self.assertEqual(rc, 0, out)
        self.assertEqual(second.read_bytes(), first.read_bytes())
        self.assertEqual(first.read_text(encoding="utf-8").count("never assigned"), 1)

    def test_a_row_the_ledger_held_and_the_page_dropped_is_not_declared(self):
        self.session([question("Q1"), question("Q3")], [])
        ledger = self.ledger(
            "- Q1 | open | round 1 | Question Q1? |\n- Q3 | open | round 1 | Question Q3? |\n"
        )
        rc, out = self.rp("sync-ledger", "--ledger", str(ledger))
        self.assertEqual(rc, 0, out)
        self.assertNotIn("never assigned", ledger.read_text(encoding="utf-8"))
        rc, verdict = self.check("--ledger", ledger)
        self.assertEqual(rc, 2, verdict)
        self.assertIn("no row for Q2", verdict)

    def test_a_question_the_page_once_recorded_is_never_declared(self):
        self.session(
            [question("Q1"), question("Q2"), question("Q3")],
            [event(1, "Q2", "accept")],
        )
        self.drop_question("Q2")
        ledger = self.export("ledger")
        self.assertNotIn("never assigned", ledger.read_text(encoding="utf-8"))
        rc, verdict = self.check("--ledger", ledger)
        self.assertEqual(rc, 2, verdict)

    def test_an_id_only_the_last_ledger_check_recorded_is_never_declared(self):
        self.session([question("Q1"), question("Q2"), question("Q3")], [])
        ledger = self.ledger(
            "- Q1 | open | round 1 | Question Q1? |\n"
            "- Q2 | answered | round 1 | Question Q2? | free-text: settled here\n"
            "- Q3 | open | round 1 | Question Q3? |\n"
        )
        rc, out = self.rp("ledger-check", "--ledger", str(ledger))
        self.assertEqual(rc, 6, out)
        doc = json.loads((self.dir / "questions.json").read_text(encoding="utf-8"))
        self.assertEqual(doc["meta"]["ledgerSync"]["rows"], ["Q2"])
        self.drop_question("Q2")
        self.assertNotIn(
            "never assigned", self.export("ledger").read_text(encoding="utf-8")
        )

    def test_a_question_lost_with_no_record_is_declared_the_limit(self):
        self.session([question("Q1"), question("Q2"), question("Q3")], [])
        self.drop_question("Q2")
        self.assertIn(
            "- gap | Q2-Q2 | never assigned\n",
            self.export("ledger").read_text(encoding="utf-8"),
        )


class TestTopicTag(SessionCase):
    """`topic:: <plain words>` is a register tag like the rest: split off the answer, read by
    the gate as a tag, and written back byte for byte through an import and an export."""

    ROWS: ClassVar[list[str]] = [
        "- Q1 | answered | round 1 | Which store? | answer:: accepted: Postgres; "
        "topic:: Data and storage",
        "- Q2 | open | round 1 | Which cache? | depends:: Q1; topic:: Data and storage",
        "- Q3 | answered | round 2 | Which queue? | answer:: accepted: SQS; kind:: discovery; "
        "topic:: Messaging: queues & topics",
    ]
    LEDGER = (
        "# Interview ledger\n\n## Open-question register\n\n" + "\n".join(ROWS) + "\n"
    )

    def test_split_tags_peels_a_topic(self):
        cases = {
            "answer:: accepted: x; topic:: Data and storage": (
                "answer:: accepted: x",
                "topic:: Data and storage",
            ),
            "topic:: Layout; recheck:: Q2": ("", "topic:: Layout; recheck:: Q2"),
            "free-text: a; topic:: ": ("free-text: a; topic::", ""),
            "answer:: a\\; topic:: Layout": ("answer:: a\\; topic:: Layout", ""),
        }
        for res, want in cases.items():
            with self.subTest(res=res):
                self.assertEqual(exporters.split_tags(res.rstrip()), want)
                self.assertEqual(exporters.join_tags(*want), res.rstrip())

    def test_the_gate_reads_a_topic_as_a_tag(self):
        rows = [
            "- Q1 | answered | round 1 | a | topic:: Layout",
            "- Q2 | answered | round 1 | b | answer:: x\\; topic:: Layout; recheck:: Q1",
        ]
        ledger = self.tmp / "topic.md"
        ledger.write_bytes(
            (
                "# Interview ledger\n\n## Open-question register\n\n"
                + "\n".join(rows)
                + "\n"
            ).encode()
        )
        _, out = self.check("--ledger", ledger, "--procedure")
        self.assertIn(" recheck=1 ", out)
        self.assertEqual(
            re.findall(r"(Q\d+): answered row has an empty resolution", out), ["Q1"]
        )
        self.assertEqual(
            exporters.split_tags(rows[0].split(" | ")[-1]), ("", "topic:: Layout")
        )

    def test_an_import_then_export_and_sync_write_each_topic_back_byte_for_byte(self):
        ledger = self.tmp / "topics.md"
        ledger.write_bytes(self.LEDGER.encode("utf-8"))
        rc, out = self.rp("import-ledger", "--ledger", str(ledger))
        self.assertEqual(rc, 0, out)
        doc = json.loads((self.dir / "questions.json").read_text(encoding="utf-8"))
        self.assertEqual(
            doc["meta"]["seededFrom"]["tags"]["Q3"],
            "kind:: discovery; topic:: Messaging: queues & topics",
        )
        self.assertEqual(register_rows(self.export("ledger")), self.ROWS)
        rc, out = self.rp("sync-ledger", "--ledger", str(ledger))
        self.assertEqual(rc, 0, out)
        self.assertEqual(ledger.read_bytes(), self.LEDGER.encode("utf-8"))


class TestLedgerSectionsCarry(SessionCase):
    """A page export keeps the ledger's owner session, glossary lookup, ADR outcomes, round
    counts, self-answered facts and assumption sweep, as it keeps its problems and reopened
    answers."""

    SECTIONS: ClassVar[dict[str, str]] = {
        "owner session": "## Owner session\n\n- desk | s-one | 2026-12-01T10:00:00Z\n",
        "glossary lookup": "## Glossary lookup\n\noff (domain_docs)\n",
        "adr outcomes": "## ADR outcomes\n\n- every other decision | declined: easy to reverse\n",
        "round counts": "## Round counts\n\n- round 1 | opened 2 | closed 1\n",
        "self-answered facts": "## Self-answered facts\n\n- F1 | answered-from-codebase | "
        'Which queue? | SQS | infra.md:3 "queue: sqs"\n',
        "assumption sweep": "## Assumption sweep\n\n- sweep 1 | register through Q1\n"
        "- S1 | sweep 1 | undecided | decision | Q1 recommendation, retries | Q2\n\n"
        "- sweep 2 | register through Q2\n"
        "- S2 | sweep 2 | hidden-default | fact | Q2, region | F1\n",
    }
    LEDGER = (
        "# Interview ledger\n\n"
        + SECTIONS["owner session"]
        + "\n"
        + SECTIONS["glossary lookup"]
        + "\n## Open-question register\n\n"
        "- Q1 | answered | round 1 | Which store? | answer:: accepted: Postgres\n"
        "- Q2 | open | round 1 | Retry how often? |\n\n"
        + SECTIONS["round counts"]
        + "\n"
        + SECTIONS["self-answered facts"]
        + "\n"
        + SECTIONS["assumption sweep"]
        + "\n"
        + SECTIONS["adr outcomes"]
    )

    def imported(self, text):
        ledger = self.tmp / "ledger.md"
        ledger.write_bytes(text.encode("utf-8"))
        rc, out = self.rp("import-ledger", "--ledger", str(ledger))
        self.assertEqual(rc, 0, out)
        return ledger

    def exported(self, ledger, name="exported.md"):
        out = self.tmp / name
        rc, text = self.rp("export-ledger", "--ledger", str(ledger), "--out", str(out))
        self.assertEqual(rc, 0, text)
        return out

    def test_an_export_keeps_each_section_once_and_is_a_fixed_point(self):
        first = self.exported(self.imported(self.LEDGER))
        text = first.read_text(encoding="utf-8")
        for name, block in self.SECTIONS.items():
            with self.subTest(name):
                self.assertEqual(text.count(block), 1, text)
        again = self.exported(first, "again.md")
        self.assertEqual(again.read_bytes(), first.read_bytes())

    def test_a_sync_leaves_each_section_as_it_was(self):
        ledger = self.imported(self.LEDGER)
        rc, out = self.rp("sync-ledger", "--ledger", str(ledger))
        self.assertEqual(rc, 0, out)
        text = ledger.read_text(encoding="utf-8")
        for name, block in self.SECTIONS.items():
            with self.subTest(name):
                self.assertEqual(text.count(block), 1, text)

    def test_a_real_ledger_exported_from_the_page_still_passes_the_procedure_check(
        self,
    ):
        exported = self.exported(
            self.imported(SESSION_LEDGER.read_text(encoding="utf-8"))
        )
        text = exported.read_text(encoding="utf-8")
        for heading in (
            "## Glossary lookup",
            "## ADR outcomes",
            "## Assumption sweep",
            "## Self-answered facts",
            "## Reopened answers",
        ):
            self.assertEqual(text.count(f"\n{heading}\n"), 1, heading)
        brief = self.tmp / "PLAN.md"
        brief.write_text(
            "## Brief\n\n### TLDR\n- x\n\n### Problem\n- x\n\n### Goal\nx\n"
            "- Finish line: merged — checked by ci-status via the pull request's checks\n\n"
            "### Work size\n- x\n\n### Constraints\n- x\n\n### Acceptance criteria\n- x\n\n"
            "### Captured assumptions\n- x\n\n### Out-of-scope\n- x\n\n"
            "### Deferred questions\n- Q38: x\n\n## Plan\n",
            encoding="utf-8",
        )
        rc, out = self.check("--ledger", exported, "--brief", brief, "--procedure")
        self.assertEqual(rc, 0, out)
        self.assertIn("procedure=ok", out)


class TestNoEmojiNoSkillNames(SessionCase):
    def test_outputs_carry_no_emoji(self):
        self.decided()
        for what in ("ledger", "brief", "report"):
            text = self.export(what).read_text(encoding="utf-8")
            self.assertFalse(re.search("[\U0001f300-\U0001faff☀-➿]", text), what)


if __name__ == "__main__":
    unittest.main()
