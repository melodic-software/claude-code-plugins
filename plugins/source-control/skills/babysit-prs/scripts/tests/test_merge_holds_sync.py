# test-scope: scripts/sync-hold-floor.py docs/conventions/pr-pipeline.yaml docs/conventions/pr-pipeline/pr-pipeline.schema.json lib/merge-readiness.sh .github/actions/* .github/scripts/* .github/workflows/* .github/recurring-schedule.json
# test-scope: plugins/source-control/skills/babysit-prs/scripts/babysit_*.py plugins/source-control/skills/babysit-prs/scripts/diff_risk.py plugins/source-control/lib/merge-holds.mjs lib/prerequisites.mjs lib/publish-gate.mjs plugins/evals/skills/plugin-eval/scripts/noise-report.py plugins/evals/skills/plugin-eval/scripts/run-validity.py plugins/evals/skills/plugin-eval/scripts/win-test.py plugins/evals/skills/validate/scripts/validate-cases.py plugins/harness-ops/skills/inventory/scripts/parser_reader.py plugins/performance/scripts/ratchet.py plugins/work-items/scripts/charge-words.json scripts/check-declared-prerequisites.mjs scripts/validate-plugin-contracts.mjs plugins/evals/scripts/case_covers.py
# test-scope: lib/merge-hold-labels.json lib/carry-refuses.json plugins/source-control/.claude-plugin/plugin.json lib/cli-version-check.mjs plugins/formal-verification/lib/config-cascade.mjs plugins/formal-verification/lib/yaml-subset.mjs plugins/formal-verification/scripts/check.mjs plugins/formal-verification/scripts/settings.mjs scripts/credential-legs/*.mjs scripts/sync-credential-legs.mjs plugins/work-items/skills/triage/schemas/ci-verdict.schema.json plugins/work-items/skills/triage/scripts/check-ci-verdict.mjs
"""Floor, closure, generated-copy, and CLI-boundary contracts for `merge-holds.mjs`.

- The copies: `scripts/sync-hold-floor.py --check` verifies the generated glob
  and hold-switch tables; `plugins/source-control/lib/merge-holds.mjs` is the
  shared copy of `.github/scripts/pr-merge/merge-holds.mjs` synced by
  `scripts/sync-shared-copies.sh`.
- The floor (owner decisions Q-FLOOR (B), Q-ENFORCE (A) and Q26 option B):
  `pathHold` holds, with no configured glob, exactly the paths `glob_match`
  matches over `diff_risk.Floor.high` (its `trust` and `gate` globs), case
  variants included; every module the floor actions load (`import_closure`) and
  every Python module deciding holds (`python_closure`, `loaded_closure`) stays
  on the floor and in `CARRY_REFUSES`.
- The CLI boundary: `babysit_merge_policy_*.py` delegates lifters, carry,
  cost-decision, net-change, exemption, and refs verdicts to `merge-holds.mjs`
  `eval` subcommands rather than hand-porting them in Python. The contract tests
  below verify the CLI boundary, serialization, and fail-closed behavior.
"""

from __future__ import annotations

import ast
import fnmatch
import importlib.util
import json
import os
import pathlib
import re
import shlex
import shutil
import subprocess
import sys
import tempfile
import unittest
from typing import Any
from unittest import mock

os.environ.setdefault("GIT_CONFIG_GLOBAL", os.devnull)
os.environ["GIT_CONFIG_NOSYSTEM"] = "1"

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent.parent))

import babysit_merge_holds_cli as merge_holds_cli
import babysit_merge_policy as policy
import babysit_merge_policy_gh as policy_gh
import diff_risk as risk
from test_floor_paths import LIFT_EXEMPT_ROWS

from tests.node_gate import needs_node

BASH = policy.resolve_bash(
    os.environ, sys.platform, lambda p: pathlib.Path(p).is_file()
)
ROOT = pathlib.Path(__file__).resolve().parents[6]
ROWS = policy.floor_paths_in(
    (ROOT / "docs/conventions/pr-pipeline.yaml").read_text(encoding="utf-8")
)
FLOOR = risk.floor_for(ROWS)
MODULE = ROOT / ".github/scripts/pr-merge/merge-holds.mjs"
FLOOR_ENTRIES = (
    ".github/actions/check-trusted-trigger/check-trusted-trigger.mjs",
    ".github/scripts/pr-merge/merge-holds.mjs",
)
ROUTE_ENTRIES = (".github/scripts/lib/github-git-api.mjs",)
IMPORT = re.compile(
    r"""(?:(?:from|import)\s*\(?|new\s+URL\()\s*["'](\.{1,2}/[^"']+)["']"""
)


def in_floor(path: str) -> bool:
    return any(risk.glob_match(g, path) for g in FLOOR.all)


def import_closure(entries: tuple[str, ...]) -> list[str]:
    seen: set[str] = set()
    todo = [ROOT / entry for entry in entries]
    while todo:
        file = todo.pop().resolve()
        name = file.relative_to(ROOT).as_posix()
        if name in seen:
            continue
        if file.is_dir():
            seen.add(f"{name}/any.yml")
            continue
        seen.add(name)
        todo.extend(
            file.parent / spec
            for spec in IMPORT.findall(file.read_text(encoding="utf-8"))
        )
    return sorted(seen)


SCRIPTS = pathlib.Path(risk.__file__).resolve().parent
PY_RUN = re.compile(
    r"""["'`][^"'`\s]*?(plugins/[^"'`\s]+\.py)["'`]"""
    r"""|\bpython3?\s+(?:-\S+\s+)*(?:\.base/)?(plugins/[^"'`\s;)]+\.py)"""
)
PY_VAR = re.compile(r"""\$\{?([A-Za-z_]\w*)\}?/([A-Za-z0-9_.-]+\.py)""")
PY_DIR = re.compile(r"""^\s*([A-Za-z_]\w*)=["']?(?:\.base/)?(plugins/[^"'\s]+)""", re.M)


def py_runs(text: str) -> list[str]:
    dirs = dict(PY_DIR.findall(text))
    return [
        *(quoted or bare for quoted, bare in PY_RUN.findall(text)),
        *(f"{dirs[var]}/{name}" for var, name in PY_VAR.findall(text) if var in dirs),
    ]


FLOOR_EXEMPT_PYTHON: frozenset[str] = frozenset()


def floor_closure(files: list[str]) -> list[str]:
    return [f for f in files if f not in FLOOR_EXEMPT_PYTHON]


def python_closure(js_files: list[str]) -> list[str]:
    todo = [
        SCRIPTS / name
        for name in ("diff_risk.py", "babysit_merge.py", "babysit_verify_evidence.py")
        if (SCRIPTS / name).is_file()
    ]
    floored = {g for g in FLOOR.all if g.endswith(".mjs") and (ROOT / g).is_file()}
    for name in sorted(floored | {n for n in js_files if (ROOT / n).is_file()}):
        for path, _ in PY_RUN.findall((ROOT / name).read_text(encoding="utf-8")):
            if path:
                todo.append(ROOT / path)
    seen: set[str] = set()
    while todo:
        file = todo.pop()
        name = file.relative_to(ROOT).as_posix()
        if name in seen:
            continue
        seen.add(name)
        for node in ast.walk(ast.parse(file.read_text(encoding="utf-8"))):
            if isinstance(node, ast.Import):
                names = [alias.name for alias in node.names]
            elif isinstance(node, ast.ImportFrom) and not node.level and node.module:
                names = [node.module]
            else:
                continue
            todo.extend(
                SCRIPTS / f"{n}.py" for n in names if (SCRIPTS / f"{n}.py").is_file()
            )
    return sorted(seen)


NODE = """
import { costHold, pathHold } from %s;
const [paths, globs] = JSON.parse(process.argv[1]);
console.log(JSON.stringify({
  cost: paths.map((path) => costHold([path], null) !== null),
  held: paths.map((path) => pathHold([path], []) !== null),
  configured: paths.map((path) => pathHold([path], globs) !== null),
}));
"""
CONFIGURED = ["Docs/Conventions/PR-Pipeline.yaml", ".github/workflows/**"]
PATHS = [
    "plugins/multi-agent/reference/defaults.yaml",
    "Plugins/Multi-Agent/Reference/Defaults.YAML",
    "plugins/multi-agent/reference/defaults.yml",
    "Pulumi.yaml",
    "infra/Pulumi.yaml",
    "infra/Pulumi.yml",
    "infra/Pulumi.json",
    "infra/pulumi.PROD.yaml",
    "infra/Pulumi.prod.yml",
    "infra/Pulumi.prod.json",
    "infra/Pulumi.md",
    "main.tf",
    "infra/main.tf.json",
    "infra/terraform.tfvars.json",
    "infra/main.json",
    "deploy/azuredeploy.json",
    "deploy/AzureDeploy.Parameters.json",
    "deploy/prereq.azuredeploy.json",
    "deploy/prereqs/prereq.azuredeploy.parameters.json",
    "deploy/azuredeploy.md",
    ".infra/net/main.TF",
    "a.tf/inside.txt",
    ".tf",
    "infra/.tf",
    "x/.tfvars",
    ".bicep",
    "a/.bicepparam",
    "infra/.x.tf",
    "infra/.terraform/x.tf",
    "vars.tfvars",
    "deploy/main.bicep",
    "deploy/main.bicepparam",
    "deploy/main.bicep.md",
    "docs/a.md",
]
FLOOR_PATHS = [
    ".github/actions/request-lane-token/action.yml",
    ".github/actions/Request-Lane-Token/index.mjs",
    ".github/actions/check-kill-switch/check-kill-switch.mjs",
    ".github/actions/CHECK-KILL-SWITCH/action.yml",
    ".github/actions/log-api-budget/rate-guard.mjs",
    ".github/actions/log-api-budget/Rate-Guard.MJS",
    ".github/actions/log-api-budget/action.yml",
    ".github/actions/log-api-budget/rate-guard.test.mjs",
    ".github/actions/log-api-budget/rate-limits.json",
    ".github/actions/log-api-budget/Rate-Limits.JSON",
    ".github/CODEOWNERS",
    ".github/codeowners",
    "CODEOWNERS",
    "docs/CodeOwners",
    ".gitmodules",
    "vendor/.GitModules",
    ".github/actions/check-trusted-trigger/action.yml",
    ".github/actions/Check-Trusted-Trigger/action.yml",
    ".github/scripts/pr-merge/rotation.mjs",
    ".github/scripts/pr-merge/rotation.test.mjs",
    "plugins/source-control/skills/babysit-prs/scripts/babysit_merge.py",
    "plugins/source-control/skills/babysit-prs/scripts/diff_risk.py",
    ".github/scripts/work-resolve-issue/report-outcome.mjs",
    "Docs/Conventions/PR-Pipeline.yaml",
    ".github/actions/other/action.yml",
    ".github/workflows/x.yml",
    "docs/CODEOWNERS.md",
    "plugins/foo/.claude-plugin/plugin.json",
]


_NODE = shutil.which("node") or "node"
_GIT = shutil.which("git") or "git"


def _run_node(
    script: str, *args: str, stdin: str | None = None
) -> subprocess.CompletedProcess[str]:
    return subprocess.run(  # noqa: S603
        [_NODE, "--input-type=module", "-e", script, *args],
        input=stdin,
        capture_output=True,
        text=True,
        check=True,
    )


def _run_cli(
    *args: str, stdin: str | None = None, check: bool = True
) -> subprocess.CompletedProcess[str]:
    return subprocess.run(  # noqa: S603
        [_NODE, str(MODULE), *args],
        input=stdin,
        capture_output=True,
        text=True,
        check=check,
    )


def module(paths: list[str]) -> dict[str, Any]:
    script = NODE % json.dumps(MODULE.as_uri())
    proc = _run_node(script, json.dumps([paths, CONFIGURED]))
    return json.loads(proc.stdout)


def _glob_samples(glob: str) -> list[str]:
    core = glob.removeprefix("**/").removesuffix("/**")
    found = [core, f"{core}x", f"x{core}", f"{core}/a", f"{core}/a/b/c.md"]
    if glob.startswith("**/"):
        found += [f"a/{core}", f"a/b/{core}/c", f"a{core}"]
    parent, _, name = core.rpartition("/")
    ext = name[name.rfind(".") :] if "." in name.lstrip(".") else ""
    if parent:
        found += [f"{parent}/other{ext}", f"{parent}/x/y{ext}"]
    return found


@unittest.skipUnless(BASH, "bash not installed")
@needs_node
class TheThreeMatchersHoldTheSamePaths(unittest.TestCase):
    """merge-holds.mjs's matchesHoldPath and ci-status's bash `hold_patterns`
    judge each sample path alike (bash's `*` crosses `/`, Node's does not),
    and neither holds a path Python's glob_match lets through. glob_match
    also covers what sits under a pattern and `X` for `X/**` (its docstring),
    so the merge gate is the widest of the three, never the narrowest."""

    def test_each_sample_path_is_held_by_all_three_or_none(self) -> None:
        globs = list(FLOOR.all)
        paths = sorted({p for g in globs for p in _glob_samples(g)})
        python = [any(risk.glob_match(g, p) for g in globs) for p in paths]
        node = _run_node(
            f"import {{ HOLD_PATH_CLASSES, matchesHoldPath }} from {json.dumps(MODULE.as_uri())};"
            ' let text = ""; for await (const chunk of process.stdin) text += chunk;'
            " const [paths, extra] = JSON.parse(text);"
            " const globs = [...extra, ...HOLD_PATH_CLASSES.map(([g]) => g)];"
            " console.log(JSON.stringify(paths.map((p) => globs.some((g) => matchesHoldPath(p, g)))));",
            stdin=json.dumps([paths, []]),
        )
        line = _hold_patterns_line()
        bash = subprocess.run(  # noqa: S603
            [
                BASH,
                "-c",
                line + "\nshopt -s nocasematch\nwhile IFS= read -r path; do"
                ' held=false; for pattern in "${hold_patterns[@]}"; do'
                ' [[ $path != $pattern ]] || held=true; done; echo "$held";'
                " done",
            ],
            input=("\n".join(paths) + "\n").encode(),
            capture_output=True,
            check=True,
        )
        node_held = json.loads(node.stdout)
        bash_held = [v == b"true" for v in bash.stdout.split()]
        for path, py, js, sh in zip(paths, python, node_held, bash_held, strict=True):
            with self.subTest(path):
                self.assertEqual(js, sh)
                self.assertTrue(py or not js, "held natively, not by the merge gate")
        self.assertIn(True, node_held)
        self.assertIn(False, node_held)


@needs_node
class TheNativeHoldsCoverTheGate(unittest.TestCase):
    def test_the_cost_paths_are_the_same(self) -> None:
        answer = module(PATHS)
        for path, held in zip(PATHS, answer["cost"], strict=True):
            with self.subTest(path):
                self.assertEqual(
                    held, any(risk.glob_match(g, path) for g in risk.COST_PATHS)
                )
        self.assertIn(True, answer["cost"])
        self.assertIn(False, answer["cost"])

    def test_the_floor_holds_the_same_paths_on_both_sides(self) -> None:
        answer = module(FLOOR_PATHS)
        self.assertEqual(
            {kind for _, kind in FLOOR.classes}, {"trust", "gate", "enforcement"}
        )
        for path, held, configured in zip(
            FLOOR_PATHS, answer["held"], answer["configured"], strict=True
        ):
            with self.subTest(path):
                on_floor = any(risk.glob_match(g, path) for g in FLOOR.high)
                self.assertEqual(held, on_floor)
                self.assertEqual(
                    configured,
                    on_floor or any(risk.glob_match(g, path) for g in CONFIGURED),
                )
        self.assertIn(True, answer["held"])
        self.assertIn(False, answer["held"])
        self.assertIn(False, answer["configured"])
        self.assertNotEqual(answer["held"], answer["configured"])

    def test_the_author_lift_is_the_gate_class_and_the_lanes_app_never_gets_it(
        self,
    ) -> None:
        gate = [g for g, kind in FLOOR.classes if kind == "gate"]
        surface = {*risk._NO_AUTHOR_LIFT, *LIFT_EXEMPT_ROWS}
        self.assertEqual(
            list(FLOOR.author_review),
            [
                g
                for g in gate
                if g not in surface and not g.startswith(".github/workflows/")
            ],
        )
        samples = [g.removeprefix("**/").replace("**", "x.mjs") for g in gate]
        self.assertEqual(module(samples)["held"], [True] * len(samples))

    def test_the_person_floor_is_the_same_list(self) -> None:
        script = (
            f"import {{ HOLD_PATH_FLOOR }} from {json.dumps(MODULE.as_uri())};"
            " console.log(JSON.stringify(HOLD_PATH_FLOOR));"
        )
        proc = _run_node(script)
        self.assertEqual(tuple(json.loads(proc.stdout)), FLOOR.high)

    def test_the_floor_holds_what_its_actions_load(self) -> None:
        files = import_closure(FLOOR_ENTRIES)
        self.assertIn(".github/actions/check-kill-switch/check-kill-switch.mjs", files)
        self.assertIn(".github/actions/log-api-budget/rate-guard.mjs", files)
        self.assertIn(".github/scripts/lib/github-client.mjs", files)
        self.assertIn(".github/scripts/lib/trusted-actors.mjs", files)
        self.assertIn(".github/actions/log-api-budget/rate-limits.json", files)
        answer = module(files)
        for path, held in zip(files, answer["held"], strict=True):
            with self.subTest(path):
                self.assertTrue(in_floor(path))
                self.assertEqual(
                    held, any(risk.glob_match(g, path) for g in FLOOR.high)
                )

    def test_the_floor_holds_the_code_that_acts_on_a_stop_route(self) -> None:
        files = sorted(import_closure(ROUTE_ENTRIES))
        self.assertIn(".github/scripts/lib/retry-fetch.mjs", files)
        answer = module(files)
        for path, held in zip(files, answer["held"], strict=True):
            with self.subTest(path):
                self.assertTrue(in_floor(path))
                self.assertEqual(
                    held, any(risk.glob_match(g, path) for g in FLOOR.high)
                )

    def test_every_pr_merge_script_is_held_for_a_person(self) -> None:
        folder = ROOT / ".github/scripts/pr-merge"
        scripts = sorted(
            f".github/scripts/pr-merge/{f.name}"
            for f in folder.iterdir()
            if f.is_file()
            and f.suffix in {".mjs", ".bash"}
            and ".test." not in f.name
            and ".fixture." not in f.name
        )
        self.assertIn(".github/scripts/pr-merge/rotation.mjs", scripts)
        held = {g for g, kind in FLOOR.classes if kind in risk.PERSON_CLASSES}
        for path in scripts:
            with self.subTest(path):
                self.assertIn(path, held)

    def test_only_the_named_python_leaves_the_floor_closure(self) -> None:
        closure = python_closure(import_closure(FLOOR_ENTRIES))
        self.assertLessEqual(
            FLOOR_EXEMPT_PYTHON,
            set(closure),
            "each named file is Python a floored script runs that takes no floor"
            " row: the owner's decision recorded in docs/contracts/loop-lane/"
            "README.md, 'When work stops for the owner', removes path holds"
            " against our own actors",
        )
        exempt = "plugins/evals/skills/plugin-eval/scripts/select-cases.py"
        unlisted = "plugins/evals/skills/plugin-eval/scripts/decide_release.py"
        runner = ".github/scripts/pr-merge/fixture-runner.mjs"
        with tempfile.TemporaryDirectory() as tmp:
            root = pathlib.Path(tmp)
            scripts = SCRIPTS.relative_to(ROOT)
            for rel, text in (
                (f"{scripts.as_posix()}/diff_risk.py", ""),
                (exempt, "import json\n"),
                (unlisted, "import json\n"),
                (
                    runner,
                    f'run("python3", ["-I", "{exempt}"]);\n'
                    f'run("python3", ["{unlisted}"]);\n',
                ),
            ):
                (root / rel).parent.mkdir(parents=True, exist_ok=True)
                (root / rel).write_text(text, encoding="utf-8")
            with mock.patch.multiple(
                sys.modules[__name__],
                ROOT=root,
                SCRIPTS=root / scripts,
                FLOOR_EXEMPT_PYTHON=frozenset({exempt}),
            ):
                fixture_closure = python_closure([runner])
                self.assertIn(
                    unlisted, fixture_closure, "the closure reaches the new file"
                )
                kept = floor_closure(fixture_closure)
                self.assertEqual(
                    [f for f in fixture_closure if f != exempt],
                    kept,
                    "only the exempt path leaves",
                )
        self.assertEqual(
            [unlisted],
            [f for f in kept if not in_floor(f)],
            "the new file has no floor row, so the floor check fails on it alone",
        )

    def test_the_floor_holds_the_python_that_decides_the_holds(self) -> None:
        files = floor_closure(python_closure(import_closure(FLOOR_ENTRIES)))
        scripts = SCRIPTS.relative_to(ROOT).as_posix()
        self.assertIn(f"{scripts}/babysit_verify_evidence.py", files)
        self.assertIn(f"{scripts}/babysit_merge.py", files)
        raised = {g for g, kind, _ in ROWS if kind in risk.PERSON_CLASSES}
        self.assertIn(f"{scripts}/babysit_verify_evidence.py", raised)
        answer = module(files)
        for path, held in zip(files, answer["held"], strict=True):
            with self.subTest(path):
                self.assertTrue(in_floor(path))
                name = pathlib.PurePosixPath(path).name
                gate = (
                    path in raised
                    or name.startswith("babysit_merge")
                    or name
                    in {
                        "diff_risk.py",
                        "babysit_review_evidence.py",
                        "babysit_risk_gate.py",
                    }
                )
                self.assertEqual(held, gate)
                self.assertEqual(path in FLOOR.review, not gate or path in raised)
        self.assertEqual(
            sorted(g for g in FLOOR.all if g.startswith(f"{scripts}/")), files
        )


class TheCopiesAreGenerated(unittest.TestCase):
    def test_every_copy_is_what_the_generator_writes(self) -> None:
        proc = subprocess.run(  # noqa: S603
            [sys.executable, "-I", str(ROOT / "scripts/sync-hold-floor.py"), "--check"],
            capture_output=True,
            text=True,
        )
        self.assertEqual(proc.returncode, 0, proc.stdout + proc.stderr)

    def test_the_bundled_merge_holds_matches_the_canonical_module(self) -> None:
        canonical = MODULE.read_text(encoding="utf-8").splitlines()
        bundled = policy.MERGE_HOLDS.read_text(encoding="utf-8").splitlines()
        self.assertTrue(
            bundled[1].startswith(
                "// GENERATED from .github/scripts/pr-merge/merge-holds.mjs"
            )
        )
        self.assertEqual([bundled[0], *bundled[3:]], canonical)

    def test_mutating_any_schema_hold_switch_default_fails_check_naming_switch(
        self,
    ) -> None:
        sync = _sync_hold_floor()
        live = sync.hold_switches()
        self.assertEqual(len(live), 9)
        schema_path = ROOT / sync.PIPELINE_SCHEMA
        merge_holds_text = (ROOT / sync.MERGE_HOLDS).read_text(encoding="utf-8")
        babysit_text = (ROOT / sync.BABYSIT_TYPES).read_text(encoding="utf-8")
        readiness_text = (ROOT / sync.MERGE_READINESS).read_text(encoding="utf-8")
        for key, value in live.items():
            with self.subTest(switch=key):
                mutated = json.loads(schema_path.read_text(encoding="utf-8"))
                node = mutated["$defs"]["merge"]["properties"]
                parts = key.split(".")[1:]
                for part in parts[:-1]:
                    node = node[part]["properties"]
                node[parts[-1]]["default"] = not value
                with tempfile.TemporaryDirectory() as tmp:
                    tmp_schema = pathlib.Path(tmp) / "pr-pipeline.schema.json"
                    tmp_schema.write_text(json.dumps(mutated), encoding="utf-8")
                    with mock.patch.object(
                        sync,
                        "hold_switches",
                        side_effect=lambda p=tmp_schema, orig=sync.hold_switches: orig(
                            p
                        ),
                    ):
                        js_out = sync.generate(sync.MERGE_HOLDS, merge_holds_text)
                        py_out = sync.generate(sync.BABYSIT_TYPES, babysit_text)
                        sh_out = sync.generate(sync.MERGE_READINESS, readiness_text)
                self.assertNotEqual(js_out, merge_holds_text, key)
                self.assertNotEqual(py_out, babysit_text, key)
                self.assertIn(key, js_out)
                if key == "merge.verify-approval-lift":
                    self.assertNotEqual(sh_out, readiness_text, key)


def _sync_hold_floor() -> Any:
    spec = importlib.util.spec_from_file_location(
        "sync_hold_floor", ROOT / "scripts/sync-hold-floor.py"
    )
    assert spec and spec.loader
    loaded = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(loaded)
    return loaded


def _hold_patterns_line() -> str:
    """ci-status's exempt-author `hold_patterns` as the generator writes them
    with `merge.diff-check.path-holds` true: the hardened list. While the
    switch is false a guard line after it empties the list for every author
    but Dependabot (test_the_workflow_list_follows_the_path_holds_switch)."""
    return _sync_hold_floor().hold_patterns("", holds=True)[0]


def _hold_patterns() -> list[str]:
    found = re.fullmatch(r"hold_patterns=\((.*)\)", _hold_patterns_line())
    assert found
    return shlex.split(found[1])


class TheScrutinyListsNameTheFloor(unittest.TestCase):
    """The review callers' `hold-paths` (prompt globs) and ci-status's
    exempt-author `hold_patterns` (bash patterns, `*` crossing `/`) each match
    every floor entry."""

    def test_the_workflow_list_follows_the_path_holds_switch(self) -> None:
        sync = _sync_hold_floor()
        listed = (
            ROOT
            / ".github/scripts/lib/fixtures/standards/components"
            / "trusted-actors"
        )
        actors = json.loads(
            (listed / "trusted-actors.json").read_text(encoding="utf-8")
        )["actors"]
        dependabot = [str(a["id"]) for a in actors if a["login"] == "dependabot[bot]"]
        self.assertEqual(dependabot, [sync.DEPENDABOT_ID])
        on = sync.hold_patterns("", holds=True)
        self.assertEqual(on, [_hold_patterns_line()])
        off = sync.hold_patterns("", holds=False)
        self.assertEqual(off[0], on[0])
        self.assertEqual(
            off[-1], f'[ "$AUTHOR_ID" = {sync.DEPENDABOT_ID} ] || hold_patterns=()'
        )
        self.assertTrue(all(line.startswith("#") for line in off[1:-1]))
        self.assertTrue(_hold_patterns())

    def test_each_list_covers_every_floor_entry(self) -> None:
        lists = {
            "hold_patterns": (
                _hold_patterns(),
                lambda pattern, entry: fnmatch.fnmatchcase(entry, pattern),
            ),
        }
        for name, (patterns, match) in lists.items():
            self.assertTrue(patterns, name)
            for entry in FLOOR.all:
                with self.subTest(list=name, entry=entry):
                    self.assertTrue(any(match(p, entry) for p in patterns))


@needs_node
class TheHoldLabelsAreTheGates(unittest.TestCase):
    """`lib/merge-hold-labels.json` is the one hand-written list;
    sync-hold-floor.py writes it into both modules (`--check` above)."""

    def test_both_join_the_binding_the_same_way(self) -> None:
        bindings = [
            ["  On Hold ", "DO-NOT-MERGE", "release-freeze"],
            [],
            None,
        ]
        script = (
            f"const m = await import({json.dumps(MODULE.as_uri())});"
            f"const bindings = {json.dumps(bindings)};"
            "console.log(JSON.stringify(bindings.map((listed) =>"
            " m.mergeHoldLabels({ config: { merge_hold_labels: listed } }))));"
        )
        proc = _run_node(script)
        want = [list(policy.merge_hold_labels(x or ())) for x in bindings]
        self.assertEqual(json.loads(proc.stdout), want)
        self.assertEqual(
            want[0], [*policy.MERGE_HOLD_LABELS, "On Hold", "release-freeze"]
        )

    def test_the_merge_queue_holds_the_same_labels_whatever_their_case(self) -> None:
        labels = [label.upper() for label in policy.MERGE_HOLD_LABELS]
        script = (
            f"const m = await import({json.dumps(MODULE.as_uri())});"
            f"const labels = {json.dumps(labels)};"
            "console.log(JSON.stringify({ list: m.MERGE_HOLD_LABELS,"
            " held: labels.map((name) => m.labelHolds([{ name }], null, 1).length) }));"
        )
        proc = _run_node(script)
        out = json.loads(proc.stdout)
        self.assertEqual(out["list"], list(policy.MERGE_HOLD_LABELS))
        self.assertEqual(out["held"], [1] * len(labels))


_HEAD = "a" * 40
_OLD = "c" * 40
_MAIN = "5" * 40
_SCRIPTS_DIR = "plugins/source-control/skills/babysit-prs/scripts"


def _pushed(files: list[str], **extra: Any) -> dict[str, Any]:
    return {
        "status": "ahead",
        "behind_by": 0,
        "files": [{"filename": f, "status": "modified", "patch": "+x"} for f in files],
        "commits": [{"sha": _HEAD}],
        "total_commits": 1,
    } | extra


@needs_node
class TheCliBoundaryDelegatesToMergeHolds(unittest.TestCase):
    """Contract tests at the `merge-holds.mjs eval` CLI boundary: Python
    delegates lifters, carry, cost-decision, net-change, exemption, and refs
    verdicts through the bundled CLI rather than hand-porting them."""

    def test_cli_eval_rejects_bad_usage_unknown_op_and_bad_json(self) -> None:
        for argv, stdin in (
            (("eval",), None),
            (("eval", "unknown-op"), "{}"),
            (("eval", "names-pull"), "{not-json"),
        ):
            with self.subTest(argv=argv):
                proc = _run_cli(*argv, stdin=stdin, check=False)
                self.assertEqual(proc.returncode, 2)
                self.assertIn("merge-holds eval:", proc.stderr)
        stream = _run_cli(
            "eval",
            "--stream",
            stdin='{"op":"names-pull","args":{"text":"see #7","number":7}}\n{"op":"nope","args":{}}\n',
        )
        replies = [json.loads(line) for line in stream.stdout.splitlines()]
        self.assertEqual(replies[0], {"ok": True, "result": True})
        self.assertFalse(replies[1]["ok"])
        self.assertIn("unknown eval operation", replies[1]["error"])

    def test_lifters_and_auto_dismissed_contract(self) -> None:
        review = {
            "id": 41,
            "user": {"id": 1, "login": "u1", "type": "User"},
            "state": "APPROVED",
            "commit_id": _HEAD,
            "submitted_at": "2026-10-26T16:41:00Z",
        }
        dismissed = review | {"state": "DISMISSED", "commit_id": _OLD}
        stale = {
            "event": "review_dismissed",
            "actor": {"login": "lanes[bot]", "type": "Bot"},
            "dismissed_review": {
                "review_id": 41,
                "state": "approved",
                "dismissal_message": None,
                "dismissal_commit_id": _HEAD,
            },
        }
        cli = json.loads(
            _run_cli(
                "eval",
                "path-lifters",
                stdin=json.dumps({"reviews": [review], "humans": [1], "head": _HEAD}),
            ).stdout
        )
        self.assertEqual(policy.path_lifters([review], {1}, _HEAD), cli)
        self.assertEqual(policy.path_lifters([review], {2}, _HEAD), [])
        dismissed_map = policy.auto_dismissed([stale])
        self.assertEqual(dismissed_map, {"41": _HEAD})
        self.assertEqual(
            policy.lifts_of([dismissed], {1}, dismissed_map),
            [("u1", _OLD, _HEAD)],
        )

    def test_carry_and_net_change_contract(self) -> None:
        patch = {
            "filename": "a.tf",
            "status": "modified",
            "patch": "@@ -1 +1 @@\n-a\n+b",
        }
        then = {
            "files": [patch],
            "commits": [{"sha": _OLD, "parents": [{"sha": _MAIN}]}],
            "total_commits": 1,
        }
        now = {
            "files": [patch],
            "commits": [
                {"sha": _OLD, "parents": [{"sha": _MAIN}]},
                {"sha": _HEAD, "parents": [{"sha": _OLD}, {"sha": _MAIN}]},
            ],
            "total_commits": 2,
        }
        self.assertTrue(policy.same_net_change(then, now))
        self.assertTrue(policy.base_merges_only(then, now, _OLD, {_MAIN}))
        self.assertTrue(policy.base_merge_carry(then, now, _OLD, {_MAIN}))
        self.assertFalse(policy.base_merge_carry(then, now, _OLD, set()))
        self.assertTrue(
            policy.approval_carry(
                then, now, _OLD, {_MAIN}, None, None, None, None, floor=FLOOR
            )
        )
        self.assertTrue(policy.ungated_since(_pushed(["docs/a.md"]), [], floor=FLOOR))
        self.assertFalse(
            policy.ungated_since(_pushed(["docs/a.md"]), ["docs/**"], floor=FLOOR)
        )
        diff = "diff --git a/a.tf b/a.tf\n--- a/a.tf\n+++ b/a.tf\n@@ -1 +1 @@\n-a\n+b\n"
        parsed = policy.diff_files(diff)
        self.assertEqual(len(parsed or []), 1)
        self.assertTrue(policy.diff_covers({"files": [patch]}, parsed))
        self.assertFalse(policy.needs_diff({"files": [patch]}))

    def test_cost_decision_notices_exemptions_and_refs_contract(self) -> None:
        self.assertTrue(policy.names_pull("approved for #7.", 7))
        self.assertFalse(policy.names_pull("approved for #70.", 7))
        self.assertEqual(
            policy.decision_gaps('**Decision recorded.** Cost: ok\nverbatim: "yes"'), []
        )
        self.assertIn("quote", policy.decision_gaps("**Decision recorded.** Cost: ok"))
        self.assertEqual(
            policy.lane_change(
                {"files": [{"filename": ".github/workflows/pr-review-hosted.yml"}]}
            ),
            "a review-lane workflow",
        )
        self.assertIsNone(policy.lane_change({"files": [{"filename": "docs/a.md"}]}))
        msg = f"claude-lane-hold lane=claude-review sha={_HEAD} criteria=cost label=needs-human"
        notices = policy.cost_notices(
            [{"annotation_level": "notice", "message": msg}],
            _HEAD,
            "2026-01-02T12:00:00Z",
        )
        self.assertEqual(policy.decided_head(notices, "2026-01-03T00:00:00Z"), _HEAD)
        moves = [{"after": _HEAD, "timestamp": "2026-01-02T11:00:00Z"}]
        self.assertIsNone(
            policy.unran_head(moves, [[_HEAD], [_HEAD]], _HEAD, "2026-01-03T00:00:00Z")
        )
        repo = {"full_name": "o/r"}
        pull = {
            "user": {"login": "melodic-standards-sync[bot]", "id": 7, "type": "Bot"},
            "head": {"ref": "chore/standards-sync", "repo": repo},
            "base": {"repo": repo},
        }
        self.assertTrue(policy.synced_copy(pull, (7,), "chore/standards-sync"))
        self.assertFalse(policy.synced_copy(pull, (8,), "chore/standards-sync"))
        self.assertTrue(
            policy.baseline_only(
                {"user": {"login": "lanes[bot]", "type": "Bot"}},
                "lanes[bot]",
                "docs/base.json",
                ["docs/base.json"],
            )
        )
        self.assertEqual(policy.refs_issue("Refs: #42\n"), (42, None))
        self.assertEqual(
            policy.refs_issue("Refs: o/r#42\n"), (None, policy.REFS_NOT_PLAIN)
        )

    def test_the_diff_read_keeps_carriage_returns_as_the_js_gate_does(self) -> None:
        base_diff = "diff --git a/a.txt b/a.txt\n--- a/a.txt\n+++ b/a.txt\n@@ -1 +1 @@\n-old\n+new\n"
        cr_diff = base_diff.replace("+new\n", "+new\r\n", 1)
        listed = {"files": [{"filename": f"f{i}"} for i in range(300)]}
        answers = {"T...O": base_diff.encode(), "T...H": cr_diff.encode()}

        def gh(args: list[str], *, binary: bool = False, **_: Any) -> Any:
            raw = answers[args[1].rsplit("/", 1)[1]]
            universal = raw.decode().replace("\r\n", "\n").replace("\r", "\n")
            out = raw if binary else universal
            return subprocess.CompletedProcess(args, 0, out, b"" if binary else "")

        with mock.patch.object(policy_gh, "gh_capture", side_effect=gh):
            diffs = policy._cap_diffs("o", "r", ["T...O", "T...H"], [listed, listed])
        self.assertEqual(diffs, [base_diff, cr_diff])
        self.assertFalse(policy.same_net_change(listed, listed, diffs))
        answers["T...H"] = b"\xff"
        with (
            mock.patch.object(policy_gh, "gh_capture", side_effect=gh),
            self.assertRaises(policy.PolicyReadError),
        ):
            policy._cap_diffs("o", "r", ["T...O", "T...H"], [listed, listed])

    def test_missing_node_fails_closed_with_policy_read_error(self) -> None:
        merge_holds_cli._close_merge_holds_worker()
        try:
            with (
                mock.patch.object(merge_holds_cli.shutil, "which", return_value=None),
                self.assertRaisesRegex(policy.PolicyReadError, "node executable"),
            ):
                policy.names_pull("for #7", 7)
        finally:
            merge_holds_cli._close_merge_holds_worker()

    def test_worker_spawns_with_stderr_devnull(self) -> None:
        merge_holds_cli._close_merge_holds_worker()
        try:
            with (
                mock.patch.object(
                    merge_holds_cli.subprocess, "Popen", wraps=subprocess.Popen
                ) as popen,
                mock.patch.object(
                    merge_holds_cli.threading,
                    "Thread",
                    wraps=merge_holds_cli.threading.Thread,
                ) as thread_cls,
            ):
                self.assertTrue(policy.names_pull("for #7", 7))
                self.assertFalse(policy.names_pull("for #70", 7))
            self.assertEqual(popen.call_count, 1)
            self.assertEqual(thread_cls.call_count, 1)
            self.assertEqual(popen.call_args.kwargs.get("stderr"), subprocess.DEVNULL)
        finally:
            merge_holds_cli._close_merge_holds_worker()

    def test_worker_read_timeout_fails_closed_and_kills_hung_worker(self) -> None:
        merge_holds_cli._close_merge_holds_worker()
        spawned: list[subprocess.Popen[str]] = []
        real_popen = subprocess.Popen

        def spawn_hung(*_args: Any, **_kwargs: Any) -> subprocess.Popen[str]:
            proc = real_popen(
                [sys.executable, "-c", "import time; time.sleep(60)"],
                stdin=subprocess.PIPE,
                stdout=subprocess.PIPE,
                stderr=subprocess.DEVNULL,
                text=True,
                encoding="utf-8",
                bufsize=1,
            )
            spawned.append(proc)
            return proc

        try:
            with (
                mock.patch.object(
                    merge_holds_cli.subprocess, "Popen", side_effect=spawn_hung
                ),
                mock.patch.object(merge_holds_cli, "_REPLY_TIMEOUT_S", 0.15),
                self.assertRaisesRegex(policy.PolicyReadError, "timed out"),
            ):
                merge_holds_cli.merge_holds_eval(
                    "names-pull", {"text": "for #7", "number": 7}
                )
            self.assertEqual(len(spawned), 1)
            self.assertIsNotNone(spawned[0].poll())
            self.assertIsNone(merge_holds_cli._worker)
        finally:
            merge_holds_cli._close_merge_holds_worker(force=True)
            for proc in spawned:
                if proc.poll() is None:
                    proc.kill()
                    proc.wait(timeout=2.0)

    def test_review_lanes_contract(self) -> None:
        js_lanes = policy.merge_holds_eval("review-lanes", {})
        cli_lanes = json.loads(_run_cli("eval", "review-lanes", stdin="{}").stdout)
        self.assertEqual(js_lanes, cli_lanes)
        py_lanes = [(wf, list(checks)) for wf, checks in policy.REVIEW_LANES]
        legacy_checks = {
            "pr-review-hosted.yml": [
                "PR Review / claude-review-status",
                "pr-review / claude-review-status",
                "PR Review / Claude",
                "pr-review / Claude",
            ],
            "pr-review-security-hosted.yml": [
                "PR Review Security / security-review",
                "pr-review-security / security-review",
                "PR Review Security / Claude",
                "pr-review-security / Claude",
            ],
        }
        self.assertEqual([wf for wf, _ in js_lanes], [wf for wf, _ in py_lanes])
        for (js_wf, js_checks), (py_wf, py_checks) in zip(
            js_lanes, py_lanes, strict=True
        ):
            with self.subTest(workflow=js_wf):
                self.assertEqual(js_wf, py_wf)
                extra = legacy_checks[py_wf]
                self.assertEqual(
                    [name for name in py_checks if name not in extra],
                    js_checks,
                )
                self.assertEqual(
                    [name for name in py_checks if name not in js_checks],
                    extra,
                )


USES = re.compile(r"uses:\s*\./(?:\.base/)?(\.github/actions/[A-Za-z0-9_.-]+)")
RUNS = re.compile(
    r"(?<![\w./-])(?:\./)?(?:\.base/)?((?:[A-Za-z0-9_-][A-Za-z0-9_.-]*/)+[A-Za-z0-9_.-]+\.(?:mjs|js|sh|bash|py))"
)
PATHSPEC_MAGIC = re.compile(r":\([a-z,]+\)\S+")


def tracked() -> set[str]:
    proc = subprocess.run(  # noqa: S603
        [_GIT, "-C", str(ROOT), "ls-files"], capture_output=True, text=True, check=True
    )
    return set(proc.stdout.splitlines())


def _workflow_files_and_entries(
    workflows: list[str], in_git: set[str]
) -> tuple[set[str], set[str]]:
    files: set[str] = set(workflows)
    entries: set[str] = set(FLOOR_ENTRIES) | set(ROUTE_ENTRIES)
    for workflow in workflows:
        text = (ROOT / workflow).read_text(encoding="utf-8")
        for action in USES.findall(text):
            for f in (ROOT / action).iterdir():
                if f.is_file() and ".test." not in f.name:
                    name = f.relative_to(ROOT).as_posix()
                    files.add(name)
                    if f.suffix == ".mjs":
                        entries.add(name)
        for script in RUNS.findall(PATHSPEC_MAGIC.sub("", text)):
            if script in in_git:
                files.add(script)
                if script.endswith(".mjs"):
                    entries.add(script)
    return files, entries


def _mjs_import_closure(entries: set[str]) -> set[str]:
    js: set[str] = set()
    todo = [ROOT / e for e in entries if e.endswith(".mjs")]
    while todo:
        file = todo.pop().resolve()
        if not file.exists():
            continue
        name = file.relative_to(ROOT).as_posix()
        if name in js:
            continue
        if file.is_dir():
            js.add(f"{name}/any.yml" if name != "." else "any.yml")
            continue
        js.add(name)
        todo.extend(
            file.parent / spec
            for spec in IMPORT.findall(file.read_text(encoding="utf-8"))
        )
    return js


def _py_import_closure(roots: list[pathlib.Path]) -> set[str]:
    py: set[str] = set()
    todo = list(roots)
    while todo:
        file = todo.pop()
        name = file.relative_to(ROOT).as_posix()
        if name in py:
            continue
        py.add(name)
        for node in ast.walk(ast.parse(file.read_text(encoding="utf-8"))):
            names = (
                [a.name for a in node.names]
                if isinstance(node, ast.Import)
                else [node.module]
                if isinstance(node, ast.ImportFrom) and not node.level and node.module
                else []
            )
            todo.extend(
                file.parent / f"{n}.py"
                for n in names
                if (file.parent / f"{n}.py").is_file()
            )
    return py


def loaded_closure() -> list[str]:
    workflows = sorted(
        g
        for g in FLOOR.all
        if g.startswith(".github/workflows/") and (ROOT / g).is_file()
    )
    files, entries = _workflow_files_and_entries(workflows, tracked())
    js = _mjs_import_closure(entries)
    run = [
        ROOT / p
        for n in sorted(files | js)
        if n.endswith((".mjs", ".yml")) and (ROOT / n).is_file()
        for p in py_runs((ROOT / n).read_text(encoding="utf-8"))
        if (ROOT / p).is_file()
    ]
    py = _py_import_closure([SCRIPTS / "diff_risk.py", *run])
    return sorted(files | js | py)


class TheCarryRefusesWhatHoldPathsLoad(unittest.TestCase):
    def test_bundled_merge_holds_is_on_the_floor_and_carry_refuses(self) -> None:
        rel = policy.MERGE_HOLDS.resolve().relative_to(ROOT).as_posix()
        self.assertTrue(
            any(risk.glob_match(g, rel) for g in FLOOR.all),
            f"{rel} is not covered by FLOOR.all",
        )
        self.assertTrue(
            any(risk.glob_match(g, rel) for g in FLOOR.high),
            f"{rel} is not covered by FLOOR.high",
        )
        self.assertTrue(
            any(risk.glob_match(g, rel) for g in policy.CARRY_REFUSES),
            f"{rel} is not covered by CARRY_REFUSES",
        )

    def test_every_file_a_hold_path_loads_is_covered_by_floor_or_carry_refuses(
        self,
    ) -> None:
        files = loaded_closure()
        for name in (
            "babysit_merge_holds_cli.py",
            "babysit_merge_policy.py",
            "babysit_gh.py",
            "babysit_util.py",
        ):
            self.assertIn(f"{_SCRIPTS_DIR}/{name}", files)
        self.assertIn(".github/workflows/pr-require-checks.yml", files)
        for path in files:
            with self.subTest(path):
                self.assertTrue(
                    any(
                        risk.glob_match(g, path)
                        for g in (*FLOOR.all, *policy.CARRY_REFUSES)
                    ),
                    f"{path} is loaded by a hold path but neither held nor in CARRY_REFUSES",
                )

    @needs_node
    def test_every_file_a_hold_path_loads_stops_the_carry(self) -> None:
        for path in loaded_closure():
            with self.subTest(path):
                self.assertFalse(
                    policy.ungated_since(_pushed([path]), [], floor=FLOOR), path
                )

    @needs_node
    def test_the_carry_reads_the_config_rows_from_its_floor(self) -> None:
        path = "docs/standards/REVIEW.md"
        self.assertFalse(policy.ungated_since(_pushed([path]), [], floor=FLOOR))
        self.assertTrue(
            policy.ungated_since(_pushed([path]), [], floor=risk.floor_for())
        )


if __name__ == "__main__":
    unittest.main()
