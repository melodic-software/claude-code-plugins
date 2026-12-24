from __future__ import annotations

import datetime
import json
import sys
from pathlib import Path
from typing import Any, NamedTuple


class Inputs(NamedTuple):
    config_path: str
    found_path: str
    mode: str
    base: str
    scope_path: str
    unread_path: str
    configs_path: str
    include_configs: str


def read_json(path: str) -> Any:
    return json.loads(Path(path).read_text(encoding="utf-8"))


def read_filled_lines(path: str) -> list[str]:
    with Path(path).open(encoding="utf-8", errors="replace") as handle:
        return [line.rstrip("\n") for line in handle if line.strip()]


def correctness_rules(config: dict[str, Any]) -> dict[str, Any]:
    section: dict[str, Any] = config.get("suppressions") or {}
    rules: list[object] = section.get("correctness_rules") or []
    layers: dict[str, str] = config.get("_layers") or {}
    return {
        "rules": [str(rule) for rule in rules],
        "layer": layers.get("suppressions.correctness_rules", "bundled default"),
    }


def main(inputs: Inputs) -> None:
    found: list[dict[str, Any]] = read_json(inputs.found_path)
    counts = {
        "suppressions": len(found),
        "unjustified": sum(1 for row in found if not row["justified"]),
        "correctness": sum(1 for row in found if row.get("correctness")),
    }
    generated_at = datetime.datetime.now(datetime.timezone.utc)
    document: dict[str, Any] = {
        "schema": "code-metrics/suppressions/v1",
        "skill": "audit-suppressions",
        "generated_at": generated_at.strftime("%Y-%m-%dT%H:%M:%SZ"),
        "scope": {
            "mode": inputs.mode,
            "base": inputs.base[:12] or None,
            "files": len(read_filled_lines(inputs.scope_path)),
        },
        "correctness_rules": correctness_rules(read_json(inputs.config_path)),
        "counts": counts,
        "suppressions": found,
        "unread": read_filled_lines(inputs.unread_path),
    }
    if inputs.include_configs == "1":
        configs = read_json(inputs.configs_path)
        counts["config_exclusions"] = configs["counts"]["exclusions"]
        counts["config_exclusions_unjustified"] = configs["counts"]["unjustified"]
        document["config_files"] = configs["config_files"]
        document["config_exclusions"] = configs["exclusions"]
    print(json.dumps(document, indent=2))


if __name__ == "__main__":
    main(Inputs(*sys.argv[1:9]))
