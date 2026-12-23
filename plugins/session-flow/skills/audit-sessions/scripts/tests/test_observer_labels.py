from __future__ import annotations

import json
import re
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from typing import Any

import observer_labels

SCRIPT = Path(__file__).resolve().parents[1] / "observer_labels.py"
Row = dict[str, Any]


def write_jsonl(path: Path, rows: list[Row]) -> Path:
    path.write_text(
        "".join(json.dumps(r) + "\n" for r in rows), encoding="utf-8", newline="\n"
    )
    return path


def run(*args: str) -> tuple[int, Row]:
    result = subprocess.run(  # noqa: S603 -- test fixture runs trusted subprocess argv
        [sys.executable, str(SCRIPT), *args],
        capture_output=True,
        text=True,
        encoding="utf-8",
        timeout=60,
    )
    env: Row = json.loads(result.stdout)
    return result.returncode, env


class Case(unittest.TestCase):
    def setUp(self) -> None:
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.tmp = Path(tmp.name)

    def ok(self, *args: str) -> Row:
        code, env = run(*args)
        self.assertEqual(code, 0, env)
        data: Row = env["data"]
        return data

    def error(self, *args: str) -> str:
        code, env = run(*args)
        self.assertEqual(code, 2, env)
        self.assertEqual(env["status"], "error")
        summary: str = env["summary"]
        return summary

    def coder_files(self, field: str, columns: list[list[str | None]]) -> list[str]:
        """One labels file per coder; `columns[c][u]` is coder c's value for unit u, None when missing."""
        paths: list[str] = []
        for c, values in enumerate(columns):
            rows: list[Row] = [
                {"id": f"u{u}", field: v} for u, v in enumerate(values) if v is not None
            ]
            paths.append(str(write_jsonl(self.tmp / f"coder{c}.jsonl", rows)))
        return paths

    def alpha_of(self, field: str, columns: list[list[str | None]], *extra: str) -> Row:
        files = self.coder_files(field, columns)
        data = self.ok("alpha", "--labels", *files, "--field", field, *extra)
        row: Row = data["fields"][field]
        return row


class AlphaTests(Case):
    def test_nominal_alpha_matches_a_hand_computed_example(self) -> None:
        """Coincidences: valid-valid 4, invalid-invalid 4, valid-invalid 1 each way; n = 10, n_c = 5 each.

        alpha = 1 - (n - 1) * 2 / (2 * 5 * 5) = 1 - 18 / 50 = 0.64; 4 of 5 units agree.
        """
        row = self.alpha_of(
            "finding_valid",
            [
                ["valid", "valid", "invalid", "valid", "invalid"],
                ["valid", "valid", "invalid", "invalid", "invalid"],
            ],
        )
        self.assertEqual(row["level"], "nominal")
        self.assertAlmostEqual(row["alpha"], 0.64)
        self.assertAlmostEqual(row["raw_agreement"], 0.8)
        self.assertEqual(row["units"], 5)
        self.assertEqual(row["tier"], "decides_nothing", "0.64 is below .667")

    def test_nominal_alpha_with_missing_values_matches_krippendorff_2011(self) -> None:
        """Reliability data and nominal alpha .743 from Krippendorff (2011), "Computing Krippendorff's
        Alpha-Reliability", the four-observer example with missing values. Unit 12 has one value.
        """
        m = None
        row = self.alpha_of(
            "rule_family",
            [
                ["1", "2", "3", "3", "2", "1", "4", "1", "2", m, m, m],
                ["1", "2", "3", "3", "2", "2", "4", "1", "2", "5", m, "3"],
                [m, "3", "3", "3", "2", "3", "4", "2", "2", "5", "1", m],
                ["1", "2", "3", "3", "2", "4", "4", "1", "2", "5", "1", m],
            ],
        )
        self.assertAlmostEqual(row["alpha"], 0.743, delta=5e-4)
        self.assertEqual(row["units"], 11, "a unit with one value is not pairable")

    def test_value_uses_ordinal_alpha_that_weighs_near_misses_less(self) -> None:
        """n_negative 2, n_low 2, n_medium 1, n_high 3; the one disagreement is medium-high.

        Ordinal: delta(medium, high) = ((1 + 3) / 2)^2 = 4, observed 2 * 4 = 8, expected 624,
        alpha = 1 - 7 * 8 / 624 = 0.910256. Nominal would be 1 - 7 * 2 / 46 = 0.695652.
        """
        row = self.alpha_of(
            "value",
            [
                ["low", "medium", "high", "negative"],
                ["low", "high", "high", "negative"],
            ],
        )
        self.assertEqual(row["level"], "ordinal")
        self.assertAlmostEqual(row["alpha"], 0.910256, delta=1e-6)
        self.assertEqual(row["tier"], "decides")

    def test_bootstrap_interval_brackets_alpha_and_repeats_under_a_seed(self) -> None:
        a: list[str | None] = [
            "yes", "no", "yes", "unclear", "no", "yes", "no", "yes", "no", "yes"
        ] * 3  # fmt: skip
        b: list[str | None] = [
            "yes", "no", "no", "unclear", "no", "yes", "yes", "yes", "no", "yes"
        ] * 3  # fmt: skip
        first = self.alpha_of("would_change", [a, b], "--seed", "7")
        second = self.alpha_of("would_change", [a, b], "--seed", "7")
        low, high = first["ci95"]
        self.assertLess(low, first["alpha"])
        self.assertLess(first["alpha"], high)
        self.assertEqual(first["ci95"], second["ci95"])

    def test_a_value_outside_the_field_schema_is_an_error(self) -> None:
        files = self.coder_files("finding_valid", [["valid"], ["Valid"]])
        summary = self.error("alpha", "--labels", *files, "--field", "finding_valid")
        self.assertIn("Valid", summary)

    def test_a_field_outside_the_guide_is_an_error(self) -> None:
        files = self.coder_files("would_change", [["yes"], ["no"]])
        for command, labels in (("alpha", files), ("share", files[:1])):
            with self.subTest(command=command):
                summary = self.error(
                    command, "--labels", *labels, "--field", "wouldchange"
                )
                self.assertIn("wouldchange", summary)


class GuideTests(unittest.TestCase):
    def test_the_label_guide_lists_the_values_the_script_accepts(self) -> None:
        guide = (
            Path(observer_labels.__file__).parents[1]
            / "reference"
            / "observer-label-guide.md"
        ).read_text(encoding="utf-8")
        listed: dict[str, tuple[str, ...] | None] = {}
        for line in guide.splitlines():
            cells = [c.strip() for c in line.split("|")[1:-1]]
            if (
                len(cells) == 3
                and cells[0].startswith("`")
                and cells[0] != "`rationale`"
            ):
                values = re.findall(r"`([^`]+)`", cells[1])
                listed[cells[0].strip("`")] = tuple(values) or None
        self.assertEqual(listed, observer_labels.FIELDS)
        for field in observer_labels.ORDINAL:
            row = next(
                line for line in guide.splitlines() if line.startswith(f"| `{field}`")
            )
            order = observer_labels.FIELDS[field] or ()
            self.assertIn(" < ".join(f"`{v}`" for v in order), row, field)


def gate_row(i: int, session: str, command: str, at: str | int) -> Row:
    return {
        "id": f"g{i}",
        "stratum": "gate_observed",
        "session": session,
        "command": command,
        "at": at,
    }


STRATA = {
    "now_append": 600,
    "next_append": 250,
    "queue": 60,
    "digest": 40,
    "band_only": 25,
    "gate_observed": 12,
    "now_submit": 8,
}


def population(rare_key_size: int = 4) -> list[Row]:
    rows: list[Row] = []
    for stratum, size in STRATA.items():
        for k in range(size):
            row: Row = {"id": f"{stratum}-{k}", "stratum": stratum}
            if stratum == "gate_observed":
                row.update(
                    session=f"s{k}", command="git push", at=f"2026-12-01T10:{k:02d}:00Z"
                )
            if stratum == "now_append":
                row["rule_key"] = (
                    "r:rare"
                    if k < rare_key_size
                    else "r:two"
                    if k < rare_key_size + 2
                    else "r:big"
                )
            rows.append(row)
    return rows


class SampleTests(Case):
    def sample(self, rows: list[Row]) -> Row:
        events = write_jsonl(self.tmp / "events.jsonl", rows)
        return self.ok("sample", "--events", str(events))

    def sample_error(self, rows: list[Row]) -> str:
        events = write_jsonl(self.tmp / "events.jsonl", rows)
        return self.error("sample", "--events", str(events))

    def test_gate_unit_is_the_first_finding_per_command_with_at_most_10_per_session(
        self,
    ) -> None:
        """s1 runs 15 distinct commands twice each, written latest first so input order is not time
        order; s2 runs one command three times."""
        rows: list[Row] = []
        for k in reversed(range(15)):
            rows.append(
                gate_row(100 + k, "s1", f"git push {k}", f"2026-12-01T10:{k:02d}:30Z")
            )
            rows.append(
                gate_row(k, "s1", f"git push {k}", f"2026-12-01T10:{k:02d}:00Z")
            )
        rows.extend(
            gate_row(200 + k, "s2", "gh pr create", f"2026-12-01T11:0{k}:00Z")
            for k in range(3)
        )
        data = self.sample(rows)
        ids = {e["id"] for e in data["sample"]}
        self.assertEqual(ids, {f"g{k}" for k in range(10)} | {"g200"}, sorted(ids))
        self.assertEqual(data["strata"]["gate_observed"]["population"], 11)
        self.assertEqual(
            data["population"]["gate_unit_dropped"],
            {"repeat_command": 17, "session_cap": 5},
        )

    def test_gate_unit_orders_at_by_time_not_by_text(self) -> None:
        cases: list[tuple[str | int, str | int]] = [
            ("2026-12-01T10:00:00Z", "2026-12-01T10:00:00.500Z"),
            ("2026-12-01T11:00:00+02:00", "2026-12-01T10:00:00Z"),
            ("2026-12-01T10:00:00Z", 1796126401),
        ]
        for first, later in cases:
            with self.subTest(first=first, later=later):
                rows = [
                    gate_row(1, "s1", "git push", later),
                    gate_row(0, "s1", "git push", first),
                ]
                data = self.sample(rows)
                self.assertEqual([e["id"] for e in data["sample"]], ["g0"])

    def test_an_at_that_is_not_a_time_is_an_error(self) -> None:
        summary = self.sample_error([gate_row(0, "s1", "git push", "yesterday")])
        self.assertIn("yesterday", summary)

    def test_a_rule_key_that_is_not_a_string_is_an_error(self) -> None:
        bad_keys: list[Any] = [7, ["r:a"]]
        for key in bad_keys:
            with self.subTest(key=key):
                rows: list[Row] = [
                    {"id": f"e{k}", "stratum": "queue", "rule_key": "r:a"}
                    for k in range(3)
                ]
                rows += [
                    {"id": f"x{k}", "stratum": "queue", "rule_key": key}
                    for k in range(3)
                ]
                summary = self.sample_error(rows)
                self.assertIn("rule_key", summary)

    def test_a_stratum_outside_the_route_strata_is_an_error(self) -> None:
        rows = [
            gate_row(k, "s1", "git push", f"2026-12-01T10:0{k}:00Z") for k in range(3)
        ]
        rows[1]["stratum"] = "gate-observed"
        self.assertIn("gate-observed", self.sample_error(rows))

    def test_sample_meets_the_stratum_and_rule_key_minima_and_fills_to_100(
        self,
    ) -> None:
        data = self.sample(population())
        sample: list[Row] = data["sample"]
        self.assertEqual(len(sample), 100)
        by_stratum = dict.fromkeys(STRATA, 0)
        for e in sample:
            by_stratum[e["stratum"]] += 1
        for stratum, size in STRATA.items():
            self.assertGreaterEqual(by_stratum[stratum], min(10, size), stratum)
            self.assertEqual(
                data["strata"][stratum],
                {"population": size, "sampled": by_stratum[stratum], "uncovered": 0},
            )
        rare = sum(e.get("rule_key") == "r:rare" for e in sample)
        self.assertGreaterEqual(rare, 3, "a rule key with 4 events gets at least 3")
        self.assertGreater(
            by_stratum["now_append"],
            by_stratum["next_append"],
            "the rest is proportional",
        )
        self.assertGreater(by_stratum["next_append"], by_stratum["queue"])

    def test_sample_takes_every_event_when_the_window_holds_fewer_than_100(
        self,
    ) -> None:
        rows: list[Row] = [{"id": f"e{k}", "stratum": "digest"} for k in range(40)]
        rows.append({"id": "e3", "stratum": "queue"})
        data = self.sample(rows)
        self.assertEqual(len(data["sample"]), 40)
        self.assertEqual(
            data["population"]["duplicates"], 1, "a repeated id keeps the first"
        )
        self.assertEqual({e["weight"] for e in data["sample"]}, {1.0})

    def test_a_rule_key_cell_with_no_sampled_event_is_reported_as_uncovered(
        self,
    ) -> None:
        units: list[Row] = (
            [
                {"id": f"a{k}", "stratum": "now_append", "rule_key": "r:k"}
                for k in range(3)
            ]
            + [{"id": "q0", "stratum": "queue", "rule_key": "r:k"}]
            + [{"id": f"q{k}", "stratum": "queue"} for k in range(1, 6)]
        )
        sample = units[:3] + units[4:6]
        _, uncovered = observer_labels.weights(units, sample, {"r:k"})
        self.assertEqual(uncovered, {"now_append": 0, "queue": 1})


class ShareTests(Case):
    def test_weighted_share_reproduces_the_population_share(self) -> None:
        """900 now_append events (5 of them under one rule key) and 100 queue events.

        Every queue event and the 5 rule-key events are labeled no, the rest yes: the population share
        of no is 105 / 1000. The minima oversample queue and the rule key, so the raw share is far off.
        """
        rows: list[Row] = [
            {
                "id": f"a{k}",
                "stratum": "now_append",
                **({"rule_key": "r:k"} if k < 5 else {}),
            }
            for k in range(900)
        ] + [{"id": f"q{k}", "stratum": "queue"} for k in range(100)]
        events = write_jsonl(self.tmp / "events.jsonl", rows)
        code, env = run("sample", "--events", str(events))
        self.assertEqual(code, 0, env)
        sample_path = self.tmp / "sample.json"
        sample_path.write_text(json.dumps(env), encoding="utf-8")
        sampled: list[Row] = env["data"]["sample"]
        labels: list[Row] = [
            {
                "id": e["id"],
                "would_change": "no"
                if e["stratum"] == "queue" or e.get("rule_key")
                else "yes",
            }
            for e in sampled
        ]
        labels_path = write_jsonl(self.tmp / "labels.jsonl", labels)
        data = self.ok(
            "share",
            "--labels",
            str(labels_path),
            "--sample",
            str(sample_path),
            "--field",
            "would_change",
        )
        no: Row = data["values"]["no"]
        self.assertAlmostEqual(no["weighted_share"], 0.105)
        self.assertGreater(
            abs(no["share"] - 0.105),
            0.02,
            "the unweighted share shows the oversampling the weights undo",
        )

    def test_wilson_interval_for_10_of_100_with_unclear_kept_out(self) -> None:
        labels: list[Row] = (
            [{"id": f"n{k}", "would_change": "no"} for k in range(10)]
            + [{"id": f"y{k}", "would_change": "yes"} for k in range(90)]
            + [{"id": f"u{k}", "would_change": "unclear"} for k in range(5)]
        )
        path = write_jsonl(self.tmp / "labels.jsonl", labels)
        data = self.ok(
            "share",
            "--labels",
            str(path),
            "--field",
            "would_change",
            "--exclude",
            "unclear",
        )
        no: Row = data["values"]["no"]
        self.assertEqual(data["n"], 100)
        self.assertEqual(data["excluded"], {"unclear": 5})
        self.assertAlmostEqual(no["share"], 0.1)
        self.assertAlmostEqual(no["wilson95"][0], 0.055, delta=5e-4)
        self.assertAlmostEqual(no["wilson95"][1], 0.174, delta=5e-4)

    def test_an_exclude_value_outside_the_field_schema_is_an_error(self) -> None:
        path = write_jsonl(
            self.tmp / "labels.jsonl",
            [{"id": "a", "would_change": "no"}, {"id": "b", "would_change": "unclear"}],
        )
        summary = self.error(
            "share",
            "--labels",
            str(path),
            "--field",
            "would_change",
            "--exclude",
            "maybe",
        )
        self.assertIn("maybe", summary)


if __name__ == "__main__":
    unittest.main()
