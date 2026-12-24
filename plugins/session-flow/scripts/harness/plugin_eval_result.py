from __future__ import annotations

import json
from pathlib import Path
from typing import Any


def write_report(graded_runs: list[dict[str, Any]], path: str | Path, arm: str) -> None:
    def shared(key: str) -> str | None:
        names = {run.get(key) for run in graded_runs}
        return names.pop() if len(names) == 1 else None

    writer, reader = shared("model"), shared("reader_model")
    ran_on = writer if reader == writer else f"{writer} read by {reader}"
    cases: dict[str, list[dict[str, Any]]] = {}
    for run in graded_runs:
        if run.get("nondelivery"):
            continue
        graders = [
            {"name": probe, "passed": bool(passed), "scored": True, "weight": 1}
            for probe, passed in run["probes"].items()
        ]
        score = sum(g["passed"] for g in graders) / len(graders) if graders else None
        cases.setdefault(run["case"], []).append(
            {
                "score": score,
                "passed": score == 1,
                "error": run.get("error"),
                "graders": graders,
            }
        )
    doc = {
        "schemaVersion": 1,
        "claudeVersion": shared("cli_version"),
        "suite": {
            "name": f"resume-eval-{arm}",
            "modelOverride": ran_on if writer and reader else None,
            "judgeModel": shared("judge_model"),
        },
        "partial": False,
        "cases": [
            {"name": name, "arms": {"with": runs}} for name, runs in cases.items()
        ],
    }
    Path(path).write_text(json.dumps(doc, indent=2) + "\n", encoding="utf-8")
