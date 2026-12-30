#!/usr/bin/env python3
"""Generate the lane hold-floor copies from diff_risk, pr-pipeline.yaml and the lib/*.json lists."""

from __future__ import annotations

import difflib
import json
import os
import pathlib
import subprocess
import sys
from collections.abc import Callable, Iterable, Iterator
from typing import Protocol, cast

sys.path.insert(
    0,
    str(
        (ROOT := pathlib.Path(__file__).resolve().parent.parent)
        / "plugins/source-control/skills/babysit-prs/scripts"
    ),
)
sys.path.insert(0, str(ROOT))

import babysit_merge_policy
import diff_risk

from scripts.eval_grader_bundle_map import load_bundle_map

WORKFLOWS = ROOT / ".github/workflows"
PIPELINE = "config/pr-pipeline.yaml"
GATE_WORKFLOWS = "hold-floor GATE_WORKFLOWS"
LIFECYCLE_MAP = "lib/references/lifecycle-map.md"
FLOOR_PINS = (
    "plugins/source-control/skills/babysit-prs/scripts/tests/test_floor_paths.py"
)
SYNCED_WORKFLOW_FIX = (
    "For a workflow the standards sync delivers, leave the sync branch alone, since the bot rewrites it: "
    f"in a pull request to main, add the workflow's row to {LIFECYCLE_MAP} and its `class: gate` row "
    f"above the GATE_WORKFLOWS block in {PIPELINE}, run the script, and update the pins in {FLOOR_PINS}."
)


def marker(lines: list[str], texts: tuple[str, ...], path: str) -> int:
    found = [
        i
        for i, line in enumerate(lines)
        if any(line.lstrip("/# ").startswith(text) for text in texts)
    ]
    if len(found) != 1:
        raise SystemExit(
            f"sync-hold-floor: {path} has {len(found)} '{texts[0]}' lines, not 1"
        )
    return found[0]


def block(lines: list[str], label: str, path: str) -> tuple[int, int]:
    begin = marker(lines, (f"BEGIN {label}", f"region {label}"), path)
    end = marker(lines, (f"END {label}", f"endregion {label}"), path)
    if end < begin:
        raise SystemExit(f"sync-hold-floor: {path} ends {label} before it begins")
    return begin, end


def config_rows() -> tuple[tuple[str, str, bool], ...]:
    lines = (ROOT / PIPELINE).read_text(encoding="utf-8").split("\n")
    begin, end = block(lines, GATE_WORKFLOWS, PIPELINE)
    config = "\n".join(lines[:begin] + lines[end:])
    return cast(
        tuple[tuple[str, str, bool], ...], babysit_merge_policy.floor_paths_in(config)
    )


class FloorResult(Protocol):
    classes: tuple[tuple[str, str], ...]


class PathRules(Protocol):
    def glob_match(self, glob: str, path: str, /) -> bool: ...
    def floor_for(
        self, rows: tuple[tuple[str, str, bool], ...] = (), /
    ) -> FloorResult: ...


PATH_RULES = cast(PathRules, diff_risk)


def held_classes() -> tuple[tuple[str, str], ...]:
    return PATH_RULES.floor_for(config_rows()).classes


def undelivered_workflows() -> list[str]:
    placed = (ROOT / LIFECYCLE_MAP).read_text(encoding="utf-8")
    return [
        glob
        for glob, _, _ in config_rows()
        if glob.startswith(".github/workflows/")
        and "*" not in glob
        and not (WORKFLOWS / pathlib.PurePosixPath(glob).name).is_file()
        and f"`{pathlib.PurePosixPath(glob).name}`" not in placed
    ]


WEAKEST_CLASS_FIRST = ("enforcement", "gate", "trust")


def holds_as(kind: str, other: str) -> bool:
    return WEAKEST_CLASS_FIRST.index(other) >= WEAKEST_CLASS_FIRST.index(kind)


def is_repository_path(glob: str) -> bool:
    return not {"", ".", ".."} & set(glob.split("/"))


def misspelled_row(glob: str, kind: str) -> str:
    return (
        f"row {glob} (class {kind}) is not written as a path from the repository root, so the merge check can "
        "miss the files it means. Fix: write the path as git ls-files prints it, with no slash at either end and "
        "no empty, . or .. part; a folder ends in /**. Not a fix: deletion of the row, because the files it means "
        "then have no hold."
    )


def dead_row(glob: str, kind: str) -> str:
    return (
        f"row {glob} (class {kind}) names a file that does not exist. Fix: if the file moved, or a bundle now "
        f"builds it from another file, give that file a row with class {kind}; then delete this row. Not a fix: "
        "a placeholder file at the old path, or deletion of the row while the moved file has none."
    )


def unheld_source(glob: str, kind: str, copy: str, source: str) -> str:
    return (
        f"row {glob} (class {kind}) holds {copy}, but that file is bundled from {source}, which no row holds "
        f"with class {kind} or a stronger one ({' < '.join(WEAKEST_CLASS_FIRST)}). Fix: add a row for {source} "
        f"with class {kind}, or raise the class of the row it has, and delete this row if it names only the "
        "bundled file. Not a fix: deletion of this row alone, a weaker class for it, or a tracked copy of the "
        f"bundled file, because a change to {source} then has a weaker hold or none."
    )


def unheld_rows() -> list[str]:
    rows = config_rows()
    held = held_classes()
    bundled = load_bundle_map(ROOT)
    found: list[str] = []
    for glob, kind, _ in rows:
        unheld = [
            unheld_source(glob, kind, copy, source)
            for copy, source in bundled.items()
            if PATH_RULES.glob_match(glob, copy)
            and not any(
                holds_as(kind, other) and PATH_RULES.glob_match(row, source)
                for row, other in held
            )
        ]
        if not is_repository_path(glob):
            found.append(misspelled_row(glob, kind))
        elif unheld:
            found += unheld
        elif (
            "*" not in glob
            and glob not in WHOLE_FILES
            and glob not in bundled
            and not glob.startswith(".github/workflows/")
            and not (ROOT / glob).is_file()
        ):
            found.append(dead_row(glob, kind))
    return found


def gate_workflows() -> list[str]:
    configured = {g for g, c, _ in config_rows() if c == "gate"}
    return sorted(
        path
        for f in WORKFLOWS.iterdir()
        if f.is_file()
        and f.suffix in (".yml", ".yaml")
        and (path := f".github/workflows/{f.name}") not in configured
        and diff_risk.gated_workflow(f.stem, f.read_text(encoding="utf-8"))
    )


def floor_classes() -> list[tuple[str, str]]:
    return [
        *held_classes(),
        *((g, "gate") for g in gate_workflows()),
    ]


def gate_workflow_rows(indent: str) -> list[str]:
    return [
        line
        for g in gate_workflows()
        for line in (f"{indent}- glob: {json.dumps(g)}", f"{indent}  class: gate")
    ]


SCRUTINY_ONLY = (
    "plugins/review/skills/security-review/**",
    "plugins/review/evals/security-review-*/**",
)
HOLD_PATHS = (*(g for g, _ in floor_classes()), *SCRUTINY_ONLY)


def bash_patterns(glob: str) -> list[str]:
    if glob.endswith("/**"):
        glob = glob[:-3] + "/*"
    found = [glob[3:], "*/" + glob[3:]] if glob.startswith("**/") else [glob]
    core = glob.removeprefix("**/").removesuffix("/*")
    if any(c in core for c in "*?[") or "'" in glob:
        raise SystemExit(f"sync-hold-floor: no bash form for {glob!r}")
    return found


def cost_rows(indent: str) -> list[str]:
    return [f"{indent}{json.dumps(g)}," for g in diff_risk.COST_PATHS]


def hold_paths(indent: str) -> list[str]:
    return [f"{indent}hold-paths: |", *(f"{indent}  {g}" for g in HOLD_PATHS)]


def _is_file(path: str) -> bool:
    return pathlib.Path(path).is_file()


def path_holds() -> bool:
    bash = babysit_merge_policy.resolve_bash(os.environ, sys.platform, _is_file)
    if bash is None:
        raise SystemExit("sync-hold-floor: no usable bash found")
    found = subprocess.run(  # noqa: S603  # false-positive: resolved bash running repo-owned parse-concern-value.sh
        [
            bash,
            str(ROOT / "lib/parse-concern-value.sh"),
            "--strict",
            str(ROOT / PIPELINE),
            "merge.diff-check.path-holds",
            "false",
        ],
        capture_output=True,
        text=True,
        check=False,
    )
    value = found.stdout.strip()
    if found.returncode != 0 or value not in ("true", "false"):
        raise SystemExit(
            f"sync-hold-floor: merge.diff-check.path-holds in {PIPELINE} is not true or false: {found.stderr}"
        )
    return value == "true"


# magic-id: allow GitHub platform dependabot[bot] user ID (https://github.com/melodic-software/standards/blob/main/components/no-magic-ids/check-no-magic-ids.mjs)
DEPENDABOT_ID = "49699333"


def hold_patterns(indent: str, holds: bool | None = None) -> list[str]:
    globs = [g for g in HOLD_PATHS if g not in SCRUTINY_ONLY]
    quoted = " ".join(f"'{p}'" for g in globs for p in bash_patterns(g))
    lines = [f"{indent}hold_patterns=({quoted})"]
    if not (path_holds() if holds is None else holds):
        lines += [
            f"{indent}# merge.diff-check.path-holds is false: only Dependabot stays held.",
            f'{indent}[ "$AUTHOR_ID" = {DEPENDABOT_ID} ] || hold_patterns=()',
        ]
    return lines


HOLD_LABELS_JSON = "lib/merge-hold-labels.json"


def distinct_list(path: str, noun: str, key: Callable[[str], str] = str) -> list[str]:
    items = json.loads((ROOT / path).read_text(encoding="utf-8"))
    if (
        not isinstance(items, list)
        or not all(isinstance(x, str) and x.strip() == x and x for x in items)
        or len({key(x) for x in items}) != len(items)
    ):
        raise SystemExit(
            f"sync-hold-floor: {path} is not a list of distinct trimmed {noun}"
        )
    return items


def js_list(indent: str, name: str, items: list[str]) -> list[str]:
    return [
        f"{indent}export const {name} = Object.freeze([",
        *(f"{indent}  {json.dumps(x)}," for x in items),
        f"{indent}]);",
    ]


def py_tuple(indent: str, declaration: str, items: list[str]) -> list[str]:
    return [
        f"{indent}{declaration} = (",
        *(f"{indent}    {json.dumps(x)}," for x in items),
        f"{indent})",
    ]


def merge_hold_labels() -> list[str]:
    return distinct_list(HOLD_LABELS_JSON, "labels", str.casefold)


def js_hold_labels(indent: str) -> list[str]:
    return js_list(indent, "MERGE_HOLD_LABELS", merge_hold_labels())


def py_hold_labels(indent: str) -> list[str]:
    return py_tuple(indent, "MERGE_HOLD_LABELS", merge_hold_labels())


CARRY_REFUSES_JSON = "lib/carry-refuses.json"
CARRY_REFUSES_CORE = (
    ".github/workflows/**",
    ".github/actions/**",
    ".github/scripts/**",
    "scripts/**",
    "lib/**",
)


def carry_refuses() -> list[str]:
    globs = distinct_list(CARRY_REFUSES_JSON, "globs")
    missing = [g for g in CARRY_REFUSES_CORE if g not in globs]
    if missing:
        raise SystemExit(
            f"sync-hold-floor: {CARRY_REFUSES_JSON} drops the core globs every lane run loads: "
            + ", ".join(missing)
        )
    return globs


def js_carry_refuses(indent: str) -> list[str]:
    return js_list(indent, "CARRY_REFUSES", carry_refuses())


def py_carry_refuses(indent: str) -> list[str]:
    return py_tuple(indent, "CARRY_REFUSES: tuple[str, ...]", carry_refuses())


PIPELINE_SCHEMA = "schemas/pr-pipeline/pr-pipeline.schema.json"
NON_HOLD_SWITCH_BOOLEANS = frozenset(
    {"merge.report-only", "merge.require-verifier-verdict"}
)


def _str_dict(value: object) -> dict[str, object] | None:
    return cast(dict[str, object], value) if isinstance(value, dict) else None


def _collect_schema_hold_switches(
    props: dict[str, object], prefix: str, found: dict[str, bool]
) -> None:
    for name, raw_entry in props.items():
        entry = _str_dict(raw_entry)
        if entry is None:
            continue
        key = f"{prefix}.{name}"
        if entry.get("type") == "boolean":
            if entry.get("deprecated") is True or key in NON_HOLD_SWITCH_BOOLEANS:
                continue
            default = entry.get("default")
            if not isinstance(default, bool):
                raise SystemExit(
                    f"sync-hold-floor: {PIPELINE_SCHEMA} {key} must declare a boolean default"
                )
            found[key] = default
        elif (
            entry.get("type") == "object"
            and (nested := _str_dict(entry.get("properties"))) is not None
        ):
            _collect_schema_hold_switches(nested, key, found)


def hold_switches(schema_path: pathlib.Path | None = None) -> dict[str, bool]:
    raw = json.loads(
        (schema_path or (ROOT / PIPELINE_SCHEMA)).read_text(encoding="utf-8")
    )
    schema = _str_dict(raw)
    defs = _str_dict(schema.get("$defs")) if schema else None
    merge_def = _str_dict(defs.get("merge")) if defs else None
    merge_props = _str_dict(merge_def.get("properties")) if merge_def else None
    if merge_props is None:
        raise SystemExit(
            f"sync-hold-floor: {PIPELINE_SCHEMA} missing $defs.merge.properties"
        )
    found: dict[str, bool] = {}
    _collect_schema_hold_switches(merge_props, "merge", found)
    if not found:
        raise SystemExit(
            f"sync-hold-floor: {PIPELINE_SCHEMA} has no merge.* hold switches"
        )
    return dict(sorted(found.items()))


def js_hold_switches(indent: str) -> list[str]:
    rows = [
        f"{indent}  {json.dumps(k)}: {json.dumps(v)},"
        for k, v in hold_switches().items()
    ]
    return [
        f"{indent}export const HOLD_SWITCHES = Object.freeze({{",
        *rows,
        f"{indent}}});",
    ]


def py_hold_switches(indent: str) -> list[str]:
    rows = [f"{indent}    {json.dumps(k)}: {v!r}," for k, v in hold_switches().items()]
    return [f"{indent}HOLD_SWITCHES: dict[str, bool] = {{", *rows, f"{indent}}}"]


def sh_verify_approval_lift_default(indent: str) -> list[str]:
    return [
        f"{indent}MG_VERIFY_APPROVAL_LIFT_DEFAULT={'true' if hold_switches()['merge.verify-approval-lift'] else 'false'}"
    ]


FORMATTER_LINE_WIDTH = 100


def _json_row(glob: str, path_class: str) -> str:
    row = f"  [{json.dumps(glob)}, {json.dumps(path_class)}]"
    if len(f"{row},") <= FORMATTER_LINE_WIDTH:
        return row
    return f"  [\n    {json.dumps(glob)},\n    {json.dumps(path_class)}\n  ]"


def _json_rows(classes: Iterable[tuple[str, str]]) -> str:
    return "[\n" + ",\n".join(_json_row(g, c) for g, c in classes) + "\n]\n"


def render_hold_path_classes_json() -> str:
    return _json_rows(floor_classes())


def render_builtin_hold_path_classes_json() -> str:
    return _json_rows(PATH_RULES.floor_for().classes)


MERGE_HOLDS_MODULES = ".github/scripts/pr-merge/merge-holds"
COST_FLOOR_MODULE = f"{MERGE_HOLDS_MODULES}/hold-paths.mjs"
HOLD_SWITCHES_MODULE = f"{MERGE_HOLDS_MODULES}/hold-switches.mjs"
HOLD_LABELS_MODULE = f"{MERGE_HOLDS_MODULES}/label-holds.mjs"
CARRY_REFUSES_MODULE = f"{MERGE_HOLDS_MODULES}/approval-carry.mjs"
HOLD_PATH_CLASSES_JSON = ".github/scripts/pr-merge/hold-path-classes.json"
PLUGIN_HOLD_PATH_CLASSES_JSON = "plugins/source-control/lib/hold-path-classes.json"
BABYSIT_TYPES = (
    "plugins/source-control/skills/babysit-prs/scripts/babysit_merge_policy_types.py"
)
MERGE_READINESS = "lib/merge-readiness.sh"
WHOLE_FILES: dict[str, Callable[[], str]] = {
    HOLD_PATH_CLASSES_JSON: render_hold_path_classes_json,
    PLUGIN_HOLD_PATH_CLASSES_JSON: render_builtin_hold_path_classes_json,
}
BLOCKS = {
    PIPELINE: {GATE_WORKFLOWS: gate_workflow_rows},
    COST_FLOOR_MODULE: {"hold-floor COST_PATHS": cost_rows},
    HOLD_SWITCHES_MODULE: {"hold-switches HOLD_SWITCHES": js_hold_switches},
    HOLD_LABELS_MODULE: {"merge-hold-labels MERGE_HOLD_LABELS": js_hold_labels},
    CARRY_REFUSES_MODULE: {"carry-refuses CARRY_REFUSES": js_carry_refuses},
    "plugins/source-control/skills/babysit-prs/scripts/babysit_merge_policy.py": {
        "carry-refuses CARRY_REFUSES": py_carry_refuses,
    },
    BABYSIT_TYPES: {
        "merge-hold-labels MERGE_HOLD_LABELS": py_hold_labels,
        "hold-switches HOLD_SWITCHES": py_hold_switches,
    },
    MERGE_READINESS: {
        "hold-switches MG_VERIFY_APPROVAL_LIFT_DEFAULT": sh_verify_approval_lift_default,
    },
}


def generate(path: str, text: str) -> str:
    lines = text.split("\n")
    for label, render in BLOCKS[path].items():
        begin, end = block(lines, label, path)
        indent = lines[begin][: len(lines[begin]) - len(lines[begin].lstrip())]
        lines[begin + 1 : end] = render(indent)
    return "\n".join(lines)


def read_exact(path: str) -> str:
    with (ROOT / path).open(encoding="utf-8", newline="") as handle:
        return handle.read()


def write_exact(path: str, text: str) -> None:
    file = ROOT / path
    file.parent.mkdir(parents=True, exist_ok=True)
    with file.open("w", encoding="utf-8", newline="") as handle:
        handle.write(text)


def generated_files() -> Iterator[tuple[str, str, str]]:
    for path in BLOCKS:
        text = read_exact(path)
        yield path, text, generate(path, text)
    for path, render in WHOLE_FILES.items():
        yield path, read_exact(path) if (ROOT / path).is_file() else "", render()


def main(argv: list[str]) -> int:
    check = argv == ["--check"]
    if argv and not check:
        print("usage: python3 -I scripts/sync-hold-floor.py [--check]", file=sys.stderr)
        return 2
    if unknown := undelivered_workflows():
        print(
            f"sync-hold-floor: {PIPELINE} has floor-paths rows for workflows that do not exist: "
            f"{', '.join(unknown)}. Correct the name, or delete the row if the workflow is gone. "
            f"{SYNCED_WORKFLOW_FIX} A {LIFECYCLE_MAP} row for a workflow standards does not deliver is not "
            "a fix: scripts/check-lifecycle-map.sh fails it."
        )
        return 1
    if unheld := unheld_rows():
        for problem in unheld:
            print(f"sync-hold-floor: {PIPELINE} floor-paths: {problem}")
        print(
            "sync-hold-floor: after the fix, run python3 -I scripts/sync-hold-floor.py and update the pins "
            f"in {FLOOR_PINS}."
        )
        return 1
    stale = 0
    for path, text, want in generated_files():
        if want == text:
            continue
        stale += 1
        if check:
            sys.stdout.writelines(
                difflib.unified_diff(
                    text.splitlines(keepends=True),
                    want.splitlines(keepends=True),
                    f"a/{path}",
                    f"b/{path}",
                )
            )
        else:
            write_exact(path, want)
            print(f"sync-hold-floor: rewrote {path}")
    if check and stale:
        print(
            f"sync-hold-floor: {stale} file(s) stale. Run python3 -I scripts/sync-hold-floor.py and commit "
            f"what it rewrites. {SYNCED_WORKFLOW_FIX} Editing a generated block by hand is not a fix."
        )
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
