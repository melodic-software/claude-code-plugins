import json
import sys
from pathlib import Path
from typing import Any


def expect(holds: object, detail: object) -> None:
    if not holds:
        sys.exit(f"FAIL: {detail}")


report: dict[str, Any] = json.loads(Path(sys.argv[1]).read_text(encoding="utf-8"))
fan_out = report.get("fan_out", {})
expect(fan_out, "the report ships no fan_out section; the fourth suspect is invisible")

hooks = fan_out["hooks"]
expect(hooks["per_turn"]["count"] == 1, hooks["per_turn"])
expect(hooks["per_tool_call"]["count"] == 4, hooks["per_tool_call"])
expect(hooks["per_tool_call"]["if_gated_rows"] == 2, hooks["per_tool_call"])
expect(hooks["per_tool_call"]["distinct_commands"] == 4, hooks["per_tool_call"])

expect(hooks["by_event"]["PermissionDenied"] == 1, hooks["by_event"])
expect(hooks["other"]["count"] == 0, hooks["other"])

gated = next(
    r
    for r in hooks["by_matcher"]
    if r["event"] == "PostToolUse" and r["matcher"] == "Write|Edit"
)
expect(gated["rows"] == 2 and gated["if_gated_rows"] == 2, gated)
expect(gated["distinct_commands"] == 2, gated)

projected = {
    (r["event"], r["tool"], r["file_kind"]): r for r in hooks["projection"]["rows"]
}
markdown = projected[("PostToolUse", "Edit", ".md")]
expect(markdown["fires"] == 2, markdown)
expect(markdown["fire_always_unclassified"] == 1, markdown)
expect(projected[("PostToolUse", "Edit", ".json")]["fires"] == 1, projected)

unclassified = hooks["unclassified_rows"]
expect([r["if"] for r in unclassified] == ["Edit(*.{md,mdc})"], unclassified)
expect(unclassified[0]["reason"], unclassified)

joined = " ".join(hooks["notes"])
expect("outside the project directory" in joined, hooks["notes"])
expect("count once toward the floor" in joined, hooks["notes"])
expect("parallel" in joined, hooks["notes"])
print("OK: the hook block ships by_matcher, the projection, and unclassified rows")

shapes = [f for row in hooks["invocation_shape_findings"] for f in row["findings"]]
expect(
    "shell-form-hook-names-a-second-shell" in shapes, hooks["invocation_shape_findings"]
)

depth = fan_out["concurrency_ceilings"]["variables"][
    "CLAUDE_CODE_MAX_SUBAGENT_SPAWN_DEPTH"
]
expect(depth["above_documented_default"] is True, depth)
expect(fan_out["statusline"]["configured"] is True, fan_out["statusline"])
expect(
    "shell-form-hook-names-a-second-shell"
    in (fan_out["statusline"]["invocation_shape_findings"]),
    fan_out["statusline"],
)

resolution = fan_out["shell_resolution"]
for key in ("variable", "resolves_to", "note", "findings"):
    expect(key in resolution, (key, sorted(resolution)))
print("OK: the shell the harness wraps a shell-form command in is named in the report")
expect(
    "spawn_cost" in fan_out and "state_label" in fan_out["spawn_cost"],
    fan_out["spawn_cost"],
)
expect("fan_out" in report["timings_seconds"], report["timings_seconds"])
print("OK: fan-out layer is present in the shipped report")

context: Any = report.get("operator_context")
expect(
    context is not None,
    "the report ships no operator_context; the missing paragraph is invisible",
)
expect(context["status"] == "absent" and context["notes"] == [], context)
expect(context["source"] == "unspecified", context)
print("OK: an absent operator paragraph is reported as a fact, not omitted")

census: dict[str, Any] = report.get("kernel_objects", {})
expect(
    "supported" in census,
    "the report ships no kernel_objects section; the host-level floor is invisible",
)
expect(
    census["supported"] is False
    or census["state_label"]
    in {
        "nominal",
        "paged-pool-high",
        "token-leak",
    },
    census,
)
expect("kernel_objects" in report["timings_seconds"], report["timings_seconds"])
print("OK: kernel-object census is present in the shipped report")
