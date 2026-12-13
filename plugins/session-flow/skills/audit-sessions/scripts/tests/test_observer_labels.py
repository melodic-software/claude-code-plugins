from __future__ import annotations

import json
import re
from pathlib import Path

import pytest
from conftest import envelope, run_cli

SCRIPT = "observer_labels.py"


def write_jsonl(path: Path, rows: list[dict]) -> Path:
    path.write_text(
        "".join(json.dumps(r) + "\n" for r in rows), encoding="utf-8", newline="\n"
    )
    return path


def ok(result) -> dict:
    assert result.returncode == 0, result.stdout + result.stderr
    return envelope(result)["data"]


def coder_files(tmp_path: Path, field: str, columns: list[list]) -> list[str]:
    """One labels file per coder; `columns[c][u]` is coder c's value for unit u, None when missing."""
    paths = []
    for c, values in enumerate(columns):
        rows = [
            {"id": f"u{u}", field: v} for u, v in enumerate(values) if v is not None
        ]
        paths.append(str(write_jsonl(tmp_path / f"coder{c}.jsonl", rows)))
    return paths


def alpha_of(tmp_path: Path, field: str, columns: list[list], *extra: str) -> dict:
    files = coder_files(tmp_path, field, columns)
    data = ok(run_cli(SCRIPT, "alpha", "--labels", *files, "--field", field, *extra))
    return data["fields"][field]


def test_nominal_alpha_matches_a_hand_computed_example(tmp_path):
    """Coincidences: valid-valid 4, invalid-invalid 4, valid-invalid 1 each way; n = 10, n_c = 5 each.

    alpha = 1 - (n - 1) * 2 / (2 * 5 * 5) = 1 - 18 / 50 = 0.64; 4 of 5 units agree.
    """
    row = alpha_of(
        tmp_path,
        "finding_valid",
        [
            ["valid", "valid", "invalid", "valid", "invalid"],
            ["valid", "valid", "invalid", "invalid", "invalid"],
        ],
    )
    assert row["level"] == "nominal"
    assert row["alpha"] == pytest.approx(0.64)
    assert row["raw_agreement"] == pytest.approx(0.8)
    assert row["units"] == 5
    assert row["tier"] == "decides_nothing", "0.64 is below .667"


def test_nominal_alpha_with_missing_values_matches_krippendorff_2011(tmp_path):
    """Reliability data and nominal alpha .743 from Krippendorff (2011), "Computing Krippendorff's
    Alpha-Reliability", the four-observer example with missing values. Unit 12 has one value.
    """
    m = None
    row = alpha_of(
        tmp_path,
        "rule_family",
        [
            ["1", "2", "3", "3", "2", "1", "4", "1", "2", m, m, m],
            ["1", "2", "3", "3", "2", "2", "4", "1", "2", "5", m, "3"],
            [m, "3", "3", "3", "2", "3", "4", "2", "2", "5", "1", m],
            ["1", "2", "3", "3", "2", "4", "4", "1", "2", "5", "1", m],
        ],
    )
    assert row["alpha"] == pytest.approx(0.743, abs=5e-4)
    assert row["units"] == 11, "a unit with one value is not pairable"


def test_value_uses_ordinal_alpha_that_weighs_near_misses_less(tmp_path):
    """n_negative 2, n_low 2, n_medium 1, n_high 3; the one disagreement is medium-high.

    Ordinal: delta(medium, high) = ((1 + 3) / 2)^2 = 4, observed 2 * 4 = 8, expected 624,
    alpha = 1 - 7 * 8 / 624 = 0.910256. Nominal would be 1 - 7 * 2 / 46 = 0.695652.
    """
    row = alpha_of(
        tmp_path,
        "value",
        [
            ["low", "medium", "high", "negative"],
            ["low", "high", "high", "negative"],
        ],
    )
    assert row["level"] == "ordinal"
    assert row["alpha"] == pytest.approx(0.910256, abs=1e-6)
    assert row["tier"] == "decides"


def test_bootstrap_interval_brackets_alpha_and_repeats_under_a_seed(tmp_path):
    a = ["yes", "no", "yes", "unclear", "no", "yes", "no", "yes", "no", "yes"] * 3
    b = ["yes", "no", "no", "unclear", "no", "yes", "yes", "yes", "no", "yes"] * 3
    first = alpha_of(tmp_path, "would_change", [a, b], "--seed", "7")
    second = alpha_of(tmp_path, "would_change", [a, b], "--seed", "7")
    low, high = first["ci95"]
    assert low < first["alpha"] < high
    assert first["ci95"] == second["ci95"]


def test_a_value_outside_the_field_schema_is_an_error(tmp_path):
    files = coder_files(tmp_path, "finding_valid", [["valid"], ["Valid"]])
    result = run_cli(SCRIPT, "alpha", "--labels", *files, "--field", "finding_valid")
    assert result.returncode == 2
    assert "Valid" in envelope(result)["summary"]


@pytest.mark.parametrize("command", ["alpha", "share"])
def test_a_field_outside_the_guide_is_an_error(tmp_path, command):
    files = coder_files(tmp_path, "would_change", [["yes"], ["no"]])
    labels = files if command == "alpha" else files[:1]
    result = run_cli(SCRIPT, command, "--labels", *labels, "--field", "wouldchange")
    assert result.returncode == 2
    assert "wouldchange" in envelope(result)["summary"]


def test_the_label_guide_lists_the_values_the_script_accepts():
    import observer_labels

    guide = (
        Path(observer_labels.__file__).parents[1]
        / "reference"
        / "observer-label-guide.md"
    ).read_text(encoding="utf-8")
    listed = {}
    for line in guide.splitlines():
        cells = [c.strip() for c in line.split("|")[1:-1]]
        if len(cells) == 3 and cells[0].startswith("`") and cells[0] != "`rationale`":
            values = re.findall(r"`([^`]+)`", cells[1])
            listed[cells[0].strip("`")] = tuple(values) or None
    assert listed == observer_labels.FIELDS
    for field in observer_labels.ORDINAL:
        row = next(
            line for line in guide.splitlines() if line.startswith(f"| `{field}`")
        )
        assert " < ".join(f"`{v}`" for v in observer_labels.FIELDS[field]) in row, field


def gate_row(i: int, session: str, command: str, at: str) -> dict:
    return {
        "id": f"g{i}",
        "stratum": "gate_observed",
        "session": session,
        "command": command,
        "at": at,
    }


def test_gate_unit_is_the_first_finding_per_command_with_at_most_10_per_session(
    tmp_path,
):
    """s1 runs 15 distinct commands twice each, written latest first so input order is not time
    order; s2 runs one command three times."""
    rows = []
    for k in reversed(range(15)):
        rows.append(
            gate_row(100 + k, "s1", f"git push {k}", f"2026-12-01T10:{k:02d}:30Z")
        )
        rows.append(gate_row(k, "s1", f"git push {k}", f"2026-12-01T10:{k:02d}:00Z"))
    for k in range(3):
        rows.append(gate_row(200 + k, "s2", "gh pr create", f"2026-12-01T11:0{k}:00Z"))
    events = write_jsonl(tmp_path / "events.jsonl", rows)
    data = ok(run_cli(SCRIPT, "sample", "--events", str(events)))
    ids = {e["id"] for e in data["sample"]}
    assert ids == {f"g{k}" for k in range(10)} | {"g200"}, sorted(ids)
    assert data["strata"]["gate_observed"]["population"] == 11
    assert data["population"]["gate_unit_dropped"] == {
        "repeat_command": 17,
        "session_cap": 5,
    }


@pytest.mark.parametrize(
    "first, later",
    [
        ("2026-12-01T10:00:00Z", "2026-12-01T10:00:00.500Z"),
        ("2026-12-01T11:00:00+02:00", "2026-12-01T10:00:00Z"),
        ("2026-12-01T10:00:00Z", 1796126401),
    ],
)
def test_gate_unit_orders_at_by_time_not_by_text(tmp_path, first, later):
    rows = [gate_row(1, "s1", "git push", later), gate_row(0, "s1", "git push", first)]
    events = write_jsonl(tmp_path / "events.jsonl", rows)
    data = ok(run_cli(SCRIPT, "sample", "--events", str(events)))
    assert [e["id"] for e in data["sample"]] == ["g0"]


def test_an_at_that_is_not_a_time_is_an_error(tmp_path):
    events = write_jsonl(
        tmp_path / "events.jsonl", [gate_row(0, "s1", "git push", "yesterday")]
    )
    result = run_cli(SCRIPT, "sample", "--events", str(events))
    assert result.returncode == 2
    assert "yesterday" in envelope(result)["summary"]


@pytest.mark.parametrize("key", [7, ["r:a"]])
def test_a_rule_key_that_is_not_a_string_is_an_error(tmp_path, key):
    rows = [{"id": f"e{k}", "stratum": "queue", "rule_key": "r:a"} for k in range(3)]
    rows += [{"id": f"x{k}", "stratum": "queue", "rule_key": key} for k in range(3)]
    events = write_jsonl(tmp_path / "events.jsonl", rows)
    result = run_cli(SCRIPT, "sample", "--events", str(events))
    assert result.returncode == 2
    assert envelope(result)["status"] == "error"


def test_a_rule_key_cell_with_no_sampled_event_is_reported_as_uncovered():
    import observer_labels

    units = (
        [{"id": f"a{k}", "stratum": "now_append", "rule_key": "r:k"} for k in range(3)]
        + [{"id": "q0", "stratum": "queue", "rule_key": "r:k"}]
        + [{"id": f"q{k}", "stratum": "queue"} for k in range(1, 6)]
    )
    sample = units[:3] + units[4:6]
    _, uncovered = observer_labels.weights(units, sample, {"r:k"})
    assert uncovered == {"now_append": 0, "queue": 1}


STRATA = {
    "now_append": 600,
    "next_append": 250,
    "queue": 60,
    "digest": 40,
    "band_only": 25,
    "gate_observed": 12,
    "now_submit": 8,
}


def population(rare_key_size: int = 4) -> list[dict]:
    rows = []
    for stratum, size in STRATA.items():
        for k in range(size):
            row = {"id": f"{stratum}-{k}", "stratum": stratum}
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


def test_sample_meets_the_stratum_and_rule_key_minima_and_fills_to_100(tmp_path):
    events = write_jsonl(tmp_path / "events.jsonl", population())
    data = ok(run_cli(SCRIPT, "sample", "--events", str(events)))
    sample = data["sample"]
    assert len(sample) == 100
    by_stratum = {s: 0 for s in STRATA}
    for e in sample:
        by_stratum[e["stratum"]] += 1
    for stratum, size in STRATA.items():
        assert by_stratum[stratum] >= min(10, size), (stratum, by_stratum)
        assert data["strata"][stratum] == {
            "population": size,
            "sampled": by_stratum[stratum],
            "uncovered": 0,
        }
    rare = sum(e.get("rule_key") == "r:rare" for e in sample)
    assert rare >= 3, "a rule key with 4 events gets at least 3"
    assert by_stratum["now_append"] > by_stratum["next_append"] > by_stratum["queue"], (
        "the rest is proportional"
    )


def test_a_stratum_outside_the_route_strata_is_an_error(tmp_path):
    rows = [gate_row(k, "s1", "git push", f"2026-12-01T10:0{k}:00Z") for k in range(3)]
    rows[1]["stratum"] = "gate-observed"
    events = write_jsonl(tmp_path / "events.jsonl", rows)
    result = run_cli(SCRIPT, "sample", "--events", str(events))
    assert result.returncode == 2
    assert "gate-observed" in envelope(result)["summary"]


def test_sample_takes_every_event_when_the_window_holds_fewer_than_100(tmp_path):
    rows = [{"id": f"e{k}", "stratum": "digest"} for k in range(40)]
    rows.append({"id": "e3", "stratum": "queue"})
    data = ok(
        run_cli(
            SCRIPT, "sample", "--events", str(write_jsonl(tmp_path / "e.jsonl", rows))
        )
    )
    assert len(data["sample"]) == 40
    assert data["population"]["duplicates"] == 1, "a repeated id keeps the first"
    assert {e["weight"] for e in data["sample"]} == {1.0}


def test_weighted_share_reproduces_the_population_share(tmp_path):
    """900 now_append events (5 of them under one rule key) and 100 queue events.

    Every queue event and the 5 rule-key events are labeled no, the rest yes: the population share
    of no is 105 / 1000. The minima oversample queue and the rule key, so the raw share is far off.
    """
    rows = [
        {
            "id": f"a{k}",
            "stratum": "now_append",
            **({"rule_key": "r:k"} if k < 5 else {}),
        }
        for k in range(900)
    ] + [{"id": f"q{k}", "stratum": "queue"} for k in range(100)]
    events = write_jsonl(tmp_path / "events.jsonl", rows)
    result = run_cli(SCRIPT, "sample", "--events", str(events))
    assert result.returncode == 0, result.stderr
    sample_path = tmp_path / "sample.json"
    sample_path.write_text(result.stdout, encoding="utf-8")
    sampled = envelope(result)["data"]["sample"]
    labels = [
        {
            "id": e["id"],
            "would_change": "no"
            if e["stratum"] == "queue" or e.get("rule_key")
            else "yes",
        }
        for e in sampled
    ]
    labels_path = write_jsonl(tmp_path / "labels.jsonl", labels)
    data = ok(
        run_cli(
            SCRIPT,
            "share",
            "--labels",
            str(labels_path),
            "--sample",
            str(sample_path),
            "--field",
            "would_change",
        )
    )
    no = data["values"]["no"]
    assert no["weighted_share"] == pytest.approx(0.105)
    assert no["share"] != pytest.approx(0.105, abs=0.02), (
        "the unweighted share shows the oversampling the weights undo"
    )


def test_wilson_interval_for_10_of_100_with_unclear_kept_out(tmp_path):
    labels = (
        [{"id": f"n{k}", "would_change": "no"} for k in range(10)]
        + [{"id": f"y{k}", "would_change": "yes"} for k in range(90)]
        + [{"id": f"u{k}", "would_change": "unclear"} for k in range(5)]
    )
    path = write_jsonl(tmp_path / "labels.jsonl", labels)
    data = ok(
        run_cli(
            SCRIPT,
            "share",
            "--labels",
            str(path),
            "--field",
            "would_change",
            "--exclude",
            "unclear",
        )
    )
    no = data["values"]["no"]
    assert data["n"] == 100
    assert data["excluded"] == {"unclear": 5}
    assert no["share"] == pytest.approx(0.1)
    assert no["wilson95"][0] == pytest.approx(0.055, abs=5e-4)
    assert no["wilson95"][1] == pytest.approx(0.174, abs=5e-4)
