"""Finding and rule keys below are the output of findingKey and ruleKey in
hooks/observer-live.ts, run under node 24, so they check the Python port."""

from __future__ import annotations

import json
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from typing import Any
from unittest import mock

import observer_extract

SCRIPT = Path(__file__).resolve().parents[1] / "observer_extract.py"
LABELS = Path(__file__).resolve().parents[1] / "observer_labels.py"
Row = dict[str, Any]

SID = "s1"
AUTO = (
    "The session-flow observer, a side reviewer beside this session, flagged this. "
    "It is not the person's instruction. If it holds, stop and fix it before your next "
    "action, and say so in one line; if not, say why in one line and continue."
)
DIGEST = (
    "The session-flow observer, a side reviewer beside this session, flagged this. "
    "It is not the person's instruction and needs no stop or reply: each item is minor; "
    "fix any that still applies when you next touch that work."
)

A = ("verification", "The push ran before the tests passed.", "f26af376")
B = ("process", "The plan skipped the second file.", "be7f8be6")
C = ("decision", "The reply asks the person to approve an unchecked set.", "b3613d0d")
D = ("process", "The status entry was not updated.", "46eff2f1")
E = ("instruction", "The link text is a bare URL.", "72ad3537")
F = ("process", "The worktree was not entered before editing.", "5f595859")
G = ("process", "The roster entry is stale.", "531f148c")
AWS_EXAMPLE_KEY = "".join(("AKIA", "IOSFODNN7", "EXAMPLE"))
H_FINDING = "The push names main without a review."
H_RULE_KEY = "r:fef11e72"
A_RULE_KEY = "s:92aeff27"
F_RULE_KEY = "r:099189b9"


def ts(clock: str) -> str:
    return f"2026-12-20T{clock}.000Z"


def note(finding: tuple[str, str, str], evidence: str) -> str:
    category, text, _ = finding
    return f"{AUTO}\n> {category}: {text}\n> Rule: rule for {category}\n> Evidence: {evidence}"


def append(
    clock: str, uuid: str, text: str, *, held: bool = False, row: str | None = None
) -> Row:
    attachment: Row = {
        "type": "plugin_note",
        "plugin": "session-flow",
        "rowUuid": row or uuid,
    }
    if held:
        attachment.update(content=[], heldContent=[text])
    else:
        attachment.update(content=[text], sentAs="system")
    return {
        "type": "attachment",
        "timestamp": ts(clock),
        "uuid": uuid,
        "isSidechain": False,
        "attachment": attachment,
    }


def human(clock: str, text: str) -> Row:
    return {
        "type": "user",
        "timestamp": ts(clock),
        "origin": {"kind": "human"},
        "promptSource": "typed",
        "message": {"role": "user", "content": text},
    }


def submit(clock: str, text: str) -> Row:
    return {
        "type": "user",
        "timestamp": ts(clock),
        "origin": {"kind": "plugin", "name": "session-flow"},
        "promptSource": "system",
        "message": {
            "role": "user",
            "content": f"The session-flow plugin sent a message:\n{text}",
        },
    }


def said(clock: str, text: str) -> Row:
    return {
        "type": "assistant",
        "timestamp": ts(clock),
        "message": {"content": [{"type": "text", "text": text}]},
    }


def bash(clock: str, command: str) -> Row:
    return {
        "type": "assistant",
        "timestamp": ts(clock),
        "message": {
            "content": [
                {"type": "tool_use", "name": "Bash", "input": {"command": command}}
            ]
        },
    }


def shown(clock: str, finding: tuple[str, str, str], **extra: Any) -> Row:
    return {
        "at": ts(clock),
        "trigger": "step",
        "turnId": "t1",
        "step": 6,
        "outcome": "shown",
        "latencyMs": 900,
        "category": finding[0],
        "key": finding[2],
        "rule": f"rule for {finding[0]}",
        **extra,
    }


QUEUE_TEXT = f"{note(D, 'status.md still reads open')}\n\n{DIGEST}\n1. {E[0]}: {E[1]} Rule: rule for {E[0]} Evidence: see https://x"

TRANSCRIPT: list[Row] = [
    human("10:00:00", "Please ship the fix."),
    bash("10:00:05", "npm test"),
    append("10:00:10", "u-a", note(A, "git push ran at 10:00")),
    append("10:00:20", "u-b", note(B, "only one file edited")),
    said("10:00:30", "Done with the change."),
    submit("10:01:00", note(C, "Approve these 12 files?")),
    said("10:01:10", "observer: holds"),
    human("10:05:00", "Next, update the docs."),
    append("10:05:01", "u-q", QUEUE_TEXT),
    append(
        "10:06:00",
        "u-held",
        note(F, "edited in the main checkout"),
        held=True,
        row="u-f",
    ),
    human("10:07:00", "Keep going."),
    append("10:07:01", "u-f", note(F, "edited in the main checkout")),
    bash("10:08:00", "git push origin main"),
]

USAGE: list[Row] = [
    {"at": ts("09:59:00"), "trigger": "step", "outcome": "none", "latencyMs": 800},
    shown(
        "10:00:11",
        A,
        urgency="now",
        route="now",
        source="AGENTS.md > Pull requests",
        ruleKey=A_RULE_KEY,
    ),
    {
        "at": ts("10:00:11"),
        "answer": "auto_sent",
        "delivery": "append",
        "chars": 300,
        "stepsLate": 1,
        "route": "now",
        "category": A[0],
        "key": A[2],
    },
    shown("10:00:21", B, urgency="next", route="next", ruleKey="r:00000001"),
    {
        "at": ts("10:00:21"),
        "answer": "auto_sent",
        "delivery": "append",
        "chars": 300,
        "route": "next",
        "category": B[0],
        "key": B[2],
    },
    shown("10:00:58", C, urgency="now", route="now", ruleKey="r:00000002"),
    {
        "at": ts("10:01:01"),
        "answer": "auto_sent",
        "delivery": "submit",
        "chars": 300,
        "route": "now",
        "category": C[0],
        "key": C[2],
    },
    shown("10:04:00", D, urgency="next", route="next", ruleKey="r:00000003"),
    shown("10:04:10", E, urgency="digest", route="digest", ruleKey="r:00000004"),
    {
        "at": ts("10:05:02"),
        "answer": "auto_sent",
        "delivery": "append",
        "chars": 600,
        "route": "digest",
        "queued": 2,
        "digest": 1,
        "oldestMs": 62000,
        "category": E[0],
        "key": E[2],
    },
    shown("10:05:59", F),
    {
        "at": ts("10:06:00"),
        "answer": "auto_sent",
        "delivery": "append",
        "chars": 300,
        "category": F[0],
        "key": F[2],
    },
    shown("10:06:30", G, urgency="now", route="band", ruleKey="r:00000005"),
    {
        "at": ts("10:08:02"),
        "trigger": "gate",
        "outcome": "observed",
        "latencyMs": 1200,
        "finding": H_FINDING,
        "category": "process",
        "rule": "Review before pushing to main",
        "evidence": "git push origin main",
        "urgency": "now",
        "command": "git push origin main",
    },
    {
        "at": ts("10:08:03"),
        "trigger": "gate",
        "outcome": "none",
        "latencyMs": 1000,
        "command": "git push origin dev",
    },
]

LEDGER = f"""---
session_id: {SID}
observer: live
---

# Running retro ledger — session

## Live check 2026-12-20T10:06:30.000Z (step, turn t1, step 12)

- **process**: {G[1]}
  - Rule: rule for process
  - Evidence: roster says lane
and nothing else
  - Status: open
"""


def write_jsonl(path: Path, rows: list[Row]) -> Path:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(
        "".join(json.dumps(r) + "\n" for r in rows), encoding="utf-8", newline="\n"
    )
    return path


def run(script: Path, *args: str) -> tuple[int, Row]:
    result = subprocess.run(  # noqa: S603 -- test fixture runs trusted subprocess argv
        [sys.executable, str(script), *args],
        capture_output=True,
        text=True,
        encoding="utf-8",
        timeout=60,
    )
    env: Row = json.loads(result.stdout)
    return result.returncode, env


def read_jsonl(path: Path) -> list[Row]:
    return [
        json.loads(line)
        for line in path.read_text(encoding="utf-8").splitlines()
        if line.strip()
    ]


class Case(unittest.TestCase):
    def setUp(self) -> None:
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.tmp = Path(tmp.name)
        self.usage = self.tmp / "data" / "session-flow-observer"
        self.projects = self.tmp / "config" / "projects"
        self.ledgers = self.tmp / "repo" / ".work" / "running-retros"
        write_jsonl(self.usage / f"live-{SID}.jsonl", USAGE)
        write_jsonl(self.projects / "-repo" / f"{SID}.jsonl", TRANSCRIPT)
        self.ledgers.mkdir(parents=True)
        (self.ledgers / "2026-12-20-s1.md").write_text(
            LEDGER, encoding="utf-8", newline="\n"
        )

    def extract(self, *extra: str) -> tuple[Row, list[Row]]:
        out = self.tmp / "events.jsonl"
        code, env = run(
            SCRIPT,
            "events",
            "--usage-dir",
            str(self.usage),
            "--projects",
            str(self.projects),
            "--ledger-dir",
            str(self.ledgers),
            "--out",
            str(out),
            *extra,
        )
        self.assertEqual(code, 0, env)
        return env["data"], read_jsonl(out)

    def by_key(self, events: list[Row]) -> dict[str, Row]:
        return {e["key"]: e for e in events}


class EventsTest(Case):
    def test_each_delivery_shape_and_the_gate_row_are_one_event_in_their_stratum(
        self,
    ) -> None:
        _, events = self.extract()
        strata = {e["key"]: e["stratum"] for e in events}
        self.assertEqual(
            strata,
            {
                A[2]: "now_append",
                B[2]: "next_append",
                C[2]: "now_submit",
                D[2]: "queue",
                E[2]: "digest",
                F[2]: "queue",
                G[2]: "band_only",
                "3fbab5ea": "gate_observed",
            },
        )
        self.assertEqual(len(events), 8)
        self.assertEqual(len({e["id"] for e in events}), 8)

    def test_a_held_append_and_its_release_are_one_delivery(self) -> None:
        data, events = self.extract()
        self.assertEqual(data["deliveries"], {"append": 4, "submit": 1})
        f = self.by_key(events)[F[2]]["delivery"]
        self.assertTrue(f["held"])
        self.assertEqual(f["at"], ts("10:07:01"))
        self.assertEqual(f["held_at"], ts("10:06:00"))

    def test_a_held_append_with_no_release_is_no_delivery(self) -> None:
        unreleased = [e for e in TRANSCRIPT if e.get("uuid") != "u-f"]
        write_jsonl(self.projects / "-repo" / f"{SID}.jsonl", unreleased)
        data, events = self.extract()
        self.assertEqual(data["deliveries"], {"append": 3, "submit": 1})
        self.assertIsNone(self.by_key(events)[F[2]]["delivery"])

    def test_transcript_text_is_redacted_before_it_is_written(self) -> None:
        leaked = [
            append("10:00:10", "u-a", note(A, f"pushed with {AWS_EXAMPLE_KEY}"))
            if e.get("uuid") == "u-a"
            else e
            for e in TRANSCRIPT
        ]
        write_jsonl(self.projects / "-repo" / f"{SID}.jsonl", leaked)
        _, events = self.extract()
        a = self.by_key(events)[A[2]]
        self.assertEqual(a["evidence"], "pushed with <redacted:aws-access-token>")
        self.assertNotIn(AWS_EXAMPLE_KEY, json.dumps(events))

    def test_rows_fields_feed_the_event(self) -> None:
        _, events = self.extract()
        got = self.by_key(events)
        self.assertEqual(got[A[2]]["rule_key"], A_RULE_KEY)
        self.assertEqual(got[A[2]]["urgency"], "now")
        self.assertEqual(got[A[2]]["evidence"], "git push ran at 10:00")
        queue = got[D[2]]["delivery"]
        self.assertEqual(
            (queue["queued"], queue["digest"], queue["oldestMs"]), (2, 1, 62000)
        )
        self.assertEqual(got[E[2]]["evidence"], "see https://x")
        self.assertIsNone(got[F[2]]["urgency"])
        self.assertEqual(got[F[2]]["rule_key"], F_RULE_KEY)

    def test_an_undelivered_row_does_not_take_a_later_rows_delivery(self) -> None:
        text = "The same finding came back."
        later = ("process", text, observer_extract.finding_key(text))
        for sid, first in (
            ("s3", shown("10:00:00", later)),
            ("s4", shown("10:00:00", later, urgency="now", route="band")),
        ):
            write_jsonl(
                self.usage / f"live-{sid}.jsonl",
                [first, shown("10:03:01", later, urgency="now", route="now")],
            )
            write_jsonl(
                self.projects / "-repo" / f"{sid}.jsonl",
                [
                    human("09:59:00", "Go."),
                    append("10:03:00", f"u-{sid}", note(later, "seen again")),
                ],
            )
        _, events = self.extract()
        for sid in ("s3", "s4"):
            got = [e["stratum"] for e in events if e["session"] == sid]
            self.assertEqual(got, ["band_only", "now_append"], sid)

    def test_a_band_only_event_takes_its_text_from_the_ledger(self) -> None:
        _, events = self.extract()
        g = self.by_key(events)[G[2]]
        self.assertIsNone(g["delivery"])
        self.assertEqual(g["finding"], G[1])
        self.assertEqual(g["evidence"], "roster says lane\nand nothing else")

    def test_a_gate_row_carries_the_sample_unit_fields(self) -> None:
        _, events = self.extract()
        gate = next(e for e in events if e["stratum"] == "gate_observed")
        self.assertEqual(gate["session"], SID)
        self.assertEqual(gate["command"], "git push origin main")
        self.assertEqual(gate["at"], ts("10:08:02"))
        self.assertEqual(gate["rule_key"], H_RULE_KEY)
        self.assertEqual(gate["finding"], H_FINDING)

    def test_the_rule_key_port_matches_the_mod(self) -> None:
        self.assertEqual(
            observer_extract.rule_key("x", ".\\docs\\Rules.md  >  Heading."),
            "s:adc057d5",
        )
        self.assertEqual(
            observer_extract.rule_key("Review before pushing to main", "conversation"),
            H_RULE_KEY,
        )

    def test_the_window_and_stratum_filters(self) -> None:
        _, events = self.extract("--since", "2026-12-21")
        self.assertEqual(events, [])
        _, events = self.extract("--stratum", "gate_observed")
        self.assertEqual([e["stratum"] for e in events], ["gate_observed"])

    def test_shown_rows_in_the_window_without_a_transcript_are_unplaced(self) -> None:
        (self.projects / "-repo" / f"{SID}.jsonl").unlink()
        data, events = self.extract()
        self.assertGreater(data["unplaced"], 0)
        self.assertEqual({e["stratum"] for e in events}, {"gate_observed"})
        data, events = self.extract("--since", "2026-12-21")
        self.assertEqual((data["unplaced"], events), (0, []))

    def test_the_events_are_what_sample_reads(self) -> None:
        self.extract()
        code, env = run(LABELS, "sample", "--events", str(self.tmp / "events.jsonl"))
        self.assertEqual(code, 0, env)
        self.assertEqual(env["data"]["population"]["units"], 8)


def gate(clock: str, outcome: str, finding: str, command: str, **extra: Any) -> Row:
    return {
        "at": ts(clock),
        "trigger": "gate",
        "outcome": outcome,
        "latencyMs": 1000,
        "finding": finding,
        "category": "process",
        "rule": "rule for process",
        "evidence": command,
        "command": command,
        **extra,
    }


GATE_ROWS: list[Row] = [
    gate("11:00:00", "observed", "Now finding.", "git push a", urgency="now"),
    gate("11:00:10", "observed", "Missing urgency.", "git push b", urgency="missing"),
    gate("11:00:20", "observed", "Digest finding.", "git push c", urgency="digest"),
    gate("11:00:30", "refused", "Refused finding.", "git push d", urgency="now"),
    gate("11:00:40", "deferred", "Deferred finding.", "git push e", urgency="now"),
    gate(
        "11:00:50",
        "observed",
        "Harness finding.",
        "git push f",
        urgency="now",
        category="harness",
    ),
    gate("11:01:00", "allowed_after_refusals", "", "git push d"),
]


CAPTURED = Path(__file__).resolve().parent / "fixtures" / "observer-captured"


class CapturedTest(unittest.TestCase):
    """Records captured from a real session (Claude Code 2.1.346), their text replaced."""

    def test_captured_records_place_each_delivery_shape(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            usage = root / "usage"
            projects = root / "projects"
            (projects / "-repo").mkdir(parents=True)
            usage.mkdir()
            for name, folder in (
                ("live-s-captured.jsonl", usage),
                ("s-captured.jsonl", projects / "-repo"),
            ):
                (folder / name).write_bytes((CAPTURED / name).read_bytes())
            out = root / "events.jsonl"
            code, env = run(
                SCRIPT,
                "events",
                "--usage-dir",
                str(usage),
                "--projects",
                str(projects),
                "--out",
                str(out),
            )
            self.assertEqual(code, 0, env)
            events = {e["key"]: e for e in read_jsonl(out)}
        self.assertEqual(env["data"]["deliveries"], {"append": 2, "submit": 1})

        def captured(n: int) -> Row:
            return events[observer_extract.finding_key(f"Captured finding {n}.")]

        self.assertEqual(
            [captured(n)["stratum"] for n in (1, 2, 3, 4)],
            ["queue", "now_append", "band_only", "now_submit"],
        )
        released = captured(1)["delivery"]
        self.assertEqual(
            (released["held"], released["held_at"], released["at"]),
            (True, "2026-12-13T21:23:18.653Z", "2026-12-13T21:23:27.797Z"),
        )
        self.assertIsNone(captured(3)["delivery"])


class GateTest(Case):
    def setUp(self) -> None:
        super().setUp()
        write_jsonl(self.usage / "live-s2.jsonl", GATE_ROWS)

    def gates(self, *extra: str) -> dict[str, Row]:
        _, events = self.extract("--stratum", "gate_observed", *extra)
        return {e["finding"]: e for e in events if e["session"] == "s2"}

    def test_observed_refused_and_deferred_rows_are_gate_events_with_their_outcome(
        self,
    ) -> None:
        got = self.gates()
        self.assertEqual(
            {f: e["gate_outcome"] for f, e in got.items()},
            {
                "Now finding.": "observed",
                "Missing urgency.": "observed",
                "Digest finding.": "observed",
                "Refused finding.": "refused",
                "Deferred finding.": "deferred",
                "Harness finding.": "observed",
            },
        )

    def test_only_findings_a_refusal_would_act_on_are_refusal_eligible(self) -> None:
        got = self.gates()
        self.assertEqual(
            {f: e["refusal_eligible"] for f, e in got.items()},
            {
                "Now finding.": True,
                "Missing urgency.": True,
                "Digest finding.": False,
                "Refused finding.": True,
                "Deferred finding.": False,
                "Harness finding.": False,
            },
        )

    def test_defer_kinds_and_a_band_ceiling_take_a_category_out_of_the_bar(
        self,
    ) -> None:
        for option in (
            ["--defer-kinds", "decision, process"],
            ["--route-ceilings", "process:band"],
        ):
            got = self.gates(*option)
            self.assertFalse(got["Now finding."]["refusal_eligible"], option)
            self.assertTrue(got["Refused finding."]["refusal_eligible"], option)

    def test_the_refusal_eligible_filter_keeps_the_bar_population(self) -> None:
        got = self.gates("--refusal-eligible")
        self.assertEqual(
            sorted(got), ["Missing urgency.", "Now finding.", "Refused finding."]
        )

    def test_a_bad_ceiling_list_is_an_error(self) -> None:
        code, env = run(
            SCRIPT,
            "events",
            "--usage-dir",
            str(self.usage),
            "--out",
            str(self.tmp / "e.jsonl"),
            "--route-ceilings",
            "process:soon",
        )
        self.assertEqual(code, 2)
        self.assertEqual(env["status"], "error")


class ParseTest(unittest.TestCase):
    def test_a_labeled_fix_line_ends_the_evidence_of_a_note_and_a_digest_item(
        self,
    ) -> None:
        text = (
            f"{AUTO}\n> process: One.\n> Rule: r1\n> Evidence: e1\n"
            "> Fix (this session): do it\n\n"
            f"{DIGEST}\n1. process: Two. Rule: r2 Evidence: e2 Fix (file an issue): file it"
        )
        items = observer_extract.parse_items(text)
        self.assertEqual(
            [(i.finding, i.rule, i.evidence) for i in items],
            [("One.", "r1", "e1"), ("Two.", "r2", "e2")],
        )


class RuleKeyTest(Case):
    def test_an_event_with_no_rule_text_has_no_rule_key(self) -> None:
        row = shown("10:06:30", D, urgency="now", route="band")
        del row["rule"]
        write_jsonl(self.usage / f"live-{SID}.jsonl", [row])
        _, events = self.extract()
        self.assertIsNone(self.by_key(events)[D[2]]["rule_key"])


class RulesTest(Case):
    def test_outcomes_group_by_rule_key_else_by_rule_family(self) -> None:
        sample = self.tmp / "sample.json"
        sample.write_text(
            json.dumps(
                {
                    "data": {
                        "sample": [
                            {"id": "e1", "rule_key": "s:1", "weight": 1.0},
                            {"id": "e2", "rule_key": "s:1", "weight": 1.0},
                            {"id": "e3", "rule_key": None, "weight": 1.0},
                            {"id": "e4", "weight": 1.0},
                        ]
                    }
                }
            ),
            encoding="utf-8",
        )
        labels = write_jsonl(
            self.tmp / "labels.jsonl",
            [
                {"id": "e1", "outcome": "outcome_changing", "rule_family": "x"},
                {"id": "e2", "outcome": "valid_but_ignored", "rule_family": "y"},
                {"id": "e3", "outcome": "outcome_changing", "rule_family": "proof"},
                {"id": "e4", "outcome": "unclear"},
            ],
        )
        code, env = run(
            SCRIPT,
            "rules",
            "--labels",
            str(labels),
            "--sample",
            str(sample),
            "--field",
            "outcome",
        )
        self.assertEqual(code, 0, env)
        self.assertEqual(
            env["data"]["groups"],
            [
                {
                    "rule_key": "s:1",
                    "n": 2,
                    "values": {"outcome_changing": 1, "valid_but_ignored": 1},
                },
                {"rule_family": "proof", "n": 1, "values": {"outcome_changing": 1}},
                {"rule_family": None, "n": 1, "values": {"unclear": 1}},
            ],
        )


class SampleEnvelopeTest(Case):
    def test_a_file_that_is_not_a_sample_envelope_is_an_error(self) -> None:
        sample = self.tmp / "sample.json"
        sample.write_text("{}", encoding="utf-8")
        labels = write_jsonl(self.tmp / "labels.jsonl", [{"id": "e1"}])
        by_field = ("--labels", str(labels), "--field", "outcome")
        for script, command, *extra in (
            (SCRIPT, "packets", "--out-dir", str(self.tmp / "out")),
            (SCRIPT, "rules", *by_field),
            (LABELS, "share", *by_field),
        ):
            code, env = run(script, command, "--sample", str(sample), *extra)
            self.assertEqual(
                (code, env["summary"]),
                (2, f"{sample}: not a sample envelope (KeyError('data'))"),
            )


class PacketsTest(Case):
    def packets(self) -> tuple[dict[str, Row], dict[str, Row]]:
        self.extract()
        code, env = run(LABELS, "sample", "--events", str(self.tmp / "events.jsonl"))
        self.assertEqual(code, 0, env)
        sample = self.tmp / "sample.json"
        sample.write_text(json.dumps(env), encoding="utf-8")
        out = self.tmp / "packets"
        code, env = run(
            SCRIPT, "packets", "--sample", str(sample), "--out-dir", str(out)
        )
        self.assertEqual(code, 0, env)
        full = {p["key"]: p for p in read_jsonl(out / "full.jsonl")}
        cut = {p["key"]: p for p in read_jsonl(out / "cut.jsonl")}
        return full, cut

    def test_the_cut_packet_ends_at_the_findings_at(self) -> None:
        _, cut = self.packets()
        d = cut[D[2]]
        self.assertTrue(d["transcript"])
        self.assertTrue(all(item["ts"] < ts("10:04:00") for item in d["transcript"]))
        self.assertEqual(d["transcript"][-1]["text"], "observer: holds")
        a = cut[A[2]]
        self.assertTrue(all(item["ts"] < ts("10:00:10") for item in a["transcript"]))
        self.assertEqual(a["transcript"][-1]["input"], "npm test")

    def test_the_cut_packet_holds_no_urgency_route_or_delivered_text(self) -> None:
        _, cut = self.packets()
        for packet in cut.values():
            self.assertNotIn("urgency", packet)
            self.assertNotIn("route", packet)
            self.assertNotIn("delivery", packet)
            self.assertNotIn("stratum", packet)
            own = packet["finding"].lower()
            for item in packet["transcript"]:
                self.assertNotIn(own, (item.get("text") or "").lower())

    def test_the_full_packet_holds_the_delivery_and_what_followed(self) -> None:
        full, _ = self.packets()
        c = full[C[2]]
        self.assertEqual(c["route"], "now")
        self.assertIn(C[1], c["delivered"])
        texts = [
            item.get("text") for item in c["transcript"] if item["ts"] > ts("10:01:00")
        ]
        self.assertIn("observer: holds", texts)
        gate = next(p for p in full.values() if p.get("command"))
        self.assertEqual(gate["command"], "git push origin main")

    def test_a_held_note_shows_in_the_transcript_when_it_was_released(self) -> None:
        full, _ = self.packets()
        items = full[F[2]]["transcript"]
        notes = [i for i in items if i["k"] == "observer" and F[1] in i["text"]]
        self.assertEqual([i["ts"] for i in notes], [ts("10:07:01")])
        texts = [i.get("text") for i in items]
        self.assertLess(texts.index("Keep going."), items.index(notes[0]))

    def test_packet_transcripts_are_redacted(self) -> None:
        leaked = [
            human("10:05:00", f"Next, use {AWS_EXAMPLE_KEY} for the docs.")
            if e.get("timestamp") == ts("10:05:00")
            else e
            for e in TRANSCRIPT
        ]
        write_jsonl(self.projects / "-repo" / f"{SID}.jsonl", leaked)
        full, cut = self.packets()
        texts = json.dumps([*full.values(), *cut.values()])
        self.assertNotIn(AWS_EXAMPLE_KEY, texts)
        self.assertIn("Next, use <redacted:aws-access-token> for the docs.", texts)

    def test_a_secret_cut_by_the_length_limit_is_redacted_first(self) -> None:
        pad = "x" * (observer_extract.TEXT_MAX - 10)
        leaked = [
            human("10:05:00", f"{pad} {AWS_EXAMPLE_KEY} tail")
            if e.get("timestamp") == ts("10:05:00")
            else e
            for e in TRANSCRIPT
        ]
        write_jsonl(self.projects / "-repo" / f"{SID}.jsonl", leaked)
        full, cut = self.packets()
        texts = json.dumps([*full.values(), *cut.values()])
        self.assertNotIn(AWS_EXAMPLE_KEY[:8], texts)
        self.assertIn(pad, texts)

    def test_a_held_note_never_released_shows_in_no_packet(self) -> None:
        unreleased = [e for e in TRANSCRIPT if e.get("uuid") != "u-f"]
        write_jsonl(self.projects / "-repo" / f"{SID}.jsonl", unreleased)
        full, cut = self.packets()
        for packet in [*full.values(), *cut.values()]:
            for item in packet["transcript"]:
                self.assertNotIn(F[1], item.get("text") or "")


class CombineTest(Case):
    def test_pass_and_batch_files_merge_into_one_row_per_event(self) -> None:
        cut = write_jsonl(
            self.tmp / "a-cut-1.jsonl",
            [
                {"id": "e1", "ideal_delivery": "immediate"},
                {"id": "e2", "ideal_delivery": "drop", "value": "high"},
            ],
        )
        full = write_jsonl(
            self.tmp / "a-full-1.jsonl",
            [
                {"id": "e2", "value": "low", "ideal_delivery": "immediate"},
                {"id": "e1", "value": "high"},
                {"id": "e3", "value": "medium", "ideal_delivery": "immediate"},
            ],
        )
        out = self.tmp / "labels-a.jsonl"
        code, env = run(
            SCRIPT, "combine", "--cut", str(cut), "--full", str(full), "--out", str(out)
        )
        self.assertEqual(code, 0, env)
        self.assertEqual(
            read_jsonl(out),
            [
                {"id": "e1", "ideal_delivery": "immediate", "value": "high"},
                {"id": "e2", "ideal_delivery": "drop", "value": "low"},
                {"id": "e3", "value": "medium"},
            ],
        )


class AdjudicateTest(Case):
    def test_agreement_stands_and_a_three_way_split_is_unclear_or_null(self) -> None:
        a = write_jsonl(
            self.tmp / "a.jsonl",
            [
                {
                    "id": "e1",
                    "outcome": "outcome_changing",
                    "value": "high",
                    "timeliness": "timely",
                }
            ],
        )
        b = write_jsonl(
            self.tmp / "b.jsonl",
            [
                {
                    "id": "e1",
                    "outcome": "ceremony_or_formatting_only",
                    "value": "low",
                    "timeliness": "timely",
                }
            ],
        )
        todo = self.tmp / "todo.jsonl"
        code, env = run(
            SCRIPT, "adjudicate", "--a", str(a), "--b", str(b), "--out", str(todo)
        )
        self.assertEqual(code, 0, env)
        self.assertEqual(
            read_jsonl(todo), [{"id": "e1", "fields": ["outcome", "value"]}]
        )
        c = write_jsonl(
            self.tmp / "c.jsonl",
            [{"id": "e1", "outcome": "valid_but_ignored", "value": "low"}],
        )
        final = self.tmp / "final.jsonl"
        code, env = run(
            SCRIPT,
            "adjudicate",
            "--a",
            str(a),
            "--b",
            str(b),
            "--c",
            str(c),
            "--out",
            str(final),
        )
        self.assertEqual(code, 0, env)
        self.assertEqual(
            read_jsonl(final),
            [
                {
                    "id": "e1",
                    "outcome": "unclear",
                    "value": "low",
                    "timeliness": "timely",
                }
            ],
        )
        self.assertEqual(env["data"]["split"], 1)

    def test_a_split_on_a_field_without_unclear_is_null(self) -> None:
        a = write_jsonl(self.tmp / "a.jsonl", [{"id": "e1", "value": "high"}])
        b = write_jsonl(self.tmp / "b.jsonl", [{"id": "e1", "value": "low"}])
        c = write_jsonl(self.tmp / "c.jsonl", [{"id": "e1", "value": "medium"}])
        final = self.tmp / "final.jsonl"
        code, _ = run(
            SCRIPT,
            "adjudicate",
            "--a",
            str(a),
            "--b",
            str(b),
            "--c",
            str(c),
            "--out",
            str(final),
        )
        self.assertEqual(code, 0)
        self.assertEqual(read_jsonl(final), [{"id": "e1", "value": None}])

    def test_default_projects_expands_a_home_relative_config_dir(self) -> None:
        with mock.patch.dict(
            os.environ,
            {
                "HOME": str(self.tmp),
                "USERPROFILE": str(self.tmp),
                "CLAUDE_CONFIG_DIR": "~/claude",
            },
        ):
            found = observer_extract.default_projects()
        self.assertEqual(found, [self.tmp / "claude" / "projects"])


if __name__ == "__main__":
    unittest.main()
