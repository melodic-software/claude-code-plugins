#!/usr/bin/env python3
# test-scope: plugins/disk-hygiene/*.py plugins/disk-hygiene/*.sh plugins/disk-hygiene/*.mjs plugins/disk-hygiene/*.ps1 plugins/disk-hygiene/hooks/hooks.json plugins/disk-hygiene/skills/clean/scripts/hygiene_lib/*.py

from __future__ import annotations

import ast
import fnmatch
import importlib.util
import inspect
import io
import json
import re
import shutil
import subprocess
import sys
import tempfile
import unittest
from contextlib import ExitStack, redirect_stdout
from pathlib import Path, PurePosixPath
from typing import Any
from unittest import mock

SCRIPTS = Path(__file__).resolve().parent
if str(SCRIPTS) not in sys.path:
    sys.path.insert(0, str(SCRIPTS))

import inventory_classifiers  # noqa: E402  # script dir added above for unittest discovery

ENGINE_PATH = SCRIPTS / "hygiene.py"
_spec = importlib.util.spec_from_file_location("hygiene", ENGINE_PATH)
assert _spec and _spec.loader
hygiene = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(hygiene)

REFERENCE = Path(__file__).resolve().parents[1] / "reference"
REGISTRY = json.loads((REFERENCE / "owner-registry.json").read_text(encoding="utf-8"))
SCHEMA = json.loads(
    (REFERENCE / "owner-registry.schema.json").read_text(encoding="utf-8")
)
POLICY = json.loads((REFERENCE / "baseline-policy.json").read_text(encoding="utf-8"))

EXPECTED_IDS = {
    "docker-desktop",
    "nvidia-shader-cache",
    "cursor",
    "openai-codex-cli",
    "chezmoi",
    "pulumi",
    "claude-code-plugin-eval-run-roots",
    "claude-code-plugin-eval-docker-link-swap",
}
JSON_TYPES = {
    "object": dict,
    "array": list,
    "string": str,
    "null": type(None),
}


def _validate_list(value: list[Any], schema: dict[str, Any], where: str) -> list[str]:
    errors: list[str] = []
    if len(value) < schema.get("minItems", 0):
        errors.append(f"{where}: fewer than {schema['minItems']} items")
    if schema.get("uniqueItems") and len({json.dumps(v) for v in value}) != len(value):
        errors.append(f"{where}: items not unique")
    for index, item in enumerate(value):
        errors += validate(item, schema.get("items", {}), f"{where}[{index}]")
    return errors


def _validate_dict(
    value: dict[str, Any], schema: dict[str, Any], where: str
) -> list[str]:
    errors: list[str] = []
    if len(value) < schema.get("minProperties", 0):
        errors.append(f"{where}: fewer than {schema['minProperties']} properties")
    errors.extend(
        f"{where}: missing {key!r}"
        for key in schema.get("required", [])
        if key not in value
    )
    properties = schema.get("properties", {})
    extra = schema.get("additionalProperties", True)
    for key, item in value.items():
        if "propertyNames" in schema:
            errors += validate(key, schema["propertyNames"], f"{where}.<{key}>")
        if key in properties:
            errors += validate(item, properties[key], f"{where}.{key}")
        elif extra is False:
            errors.append(f"{where}: unexpected {key!r}")
        elif isinstance(extra, dict):
            errors += validate(item, extra, f"{where}.{key}")
    return errors


def validate(value: Any, schema: dict[str, Any], where: str = "$") -> list[str]:
    """Check the JSON Schema keywords the registry schema uses; return errors."""
    errors: list[str] = []
    if "const" in schema and value != schema["const"]:
        errors.append(f"{where}: expected {schema['const']!r}")
    if "enum" in schema and value not in schema["enum"]:
        errors.append(f"{where}: {value!r} not in {schema['enum']}")
    if "type" in schema:
        names = schema["type"] if isinstance(schema["type"], list) else [schema["type"]]
        if not any(isinstance(value, JSON_TYPES[name]) for name in names):
            return [*errors, f"{where}: expected type {names}"]
    if isinstance(value, str) and len(value) < schema.get("minLength", 0):
        errors.append(f"{where}: shorter than {schema['minLength']}")
    if isinstance(value, str) and not re.search(schema.get("pattern", ""), value):
        errors.append(f"{where}: does not match {schema['pattern']}")
    if isinstance(value, list):
        errors += _validate_list(value, schema, where)
    if isinstance(value, dict):
        errors += _validate_dict(value, schema, where)
    return errors


def pattern_segments(entry: dict[str, Any]) -> list[str]:
    return [
        segment
        for patterns in entry["path_patterns"].values()
        for pattern in patterns
        for segment in pattern.replace("\\", "/").split("/")
    ]


class OwnerRegistryTest(unittest.TestCase):
    def test_registry_validates_against_schema(self) -> None:
        self.assertEqual(validate(REGISTRY, SCHEMA), [])

    def test_validator_rejects_a_malformed_entry(self) -> None:
        bad = json.loads(json.dumps(REGISTRY))
        del bad["entries"][0]["tool"]
        bad["entries"][1]["platforms"] = ["beos"]
        self.assertEqual(len(validate(bad, SCHEMA)), 2)

    def test_every_entry_carries_a_complete_verification_record(self) -> None:
        for index, entry in enumerate(REGISTRY["entries"]):
            bad = json.loads(json.dumps(REGISTRY))
            del bad["entries"][index]["verification"]["recheck"]
            self.assertEqual(len(validate(bad, SCHEMA)), 1, entry["id"])
            bad = json.loads(json.dumps(REGISTRY))
            bad["entries"][index]["verification"]["as_of"] = "last week"
            bad["entries"][index]["verification"]["basis"] = []
            self.assertEqual(len(validate(bad, SCHEMA)), 2, entry["id"])

    def test_seeds_the_expected_owners(self) -> None:
        ids = [entry["id"] for entry in REGISTRY["entries"]]
        self.assertEqual(len(ids), len(set(ids)))
        self.assertEqual(set(ids), EXPECTED_IDS)

    def test_note_states_hint_is_not_authorization(self) -> None:
        self.assertIn("never authorization", REGISTRY["note"])

    def test_path_patterns_cover_only_declared_platforms(self) -> None:
        for entry in REGISTRY["entries"]:
            self.assertLessEqual(
                set(entry["path_patterns"]), set(entry["platforms"]), entry["id"]
            )

    def test_no_path_pattern_touches_a_protected_name(self) -> None:
        exact = {name.casefold() for name in POLICY["protected_exact_names"]}
        globs = POLICY["protected_name_globs"]
        for entry in REGISTRY["entries"]:
            for segment in pattern_segments(entry):
                self.assertNotIn(segment.casefold(), exact, entry["id"])
                for glob in globs:
                    self.assertFalse(fnmatch.fnmatchcase(segment, glob), entry["id"])


REGISTRY_TOOLS = {entry["tool"] for entry in REGISTRY["entries"]}
REGISTRY_FRAGMENTS = (
    "owner-registry",
    "owner_registry",
    "destructive_native_command",
    "read_only_command",
)
NATIVE_EVIDENCE = {"command": "fixture-manager prune --dry-run", "result": "eligible"}


def registry_matches() -> list[tuple[str, str]]:
    """Every registry path pattern with the id of the entry that owns it."""
    return sorted(
        {
            (pattern, entry["id"])
            for entry in REGISTRY["entries"]
            for patterns in entry["path_patterns"].values()
            for pattern in patterns
        }
    )


def plan_for(path: str, owner: str = "unmanaged", tier: str = "high") -> dict[str, Any]:
    item: dict[str, Any] = {
        "path": path,
        "tier": tier,
        "provenance": "fixture convention documents this as abandoned staging",
        "reason": "fixture provenance identifies an abandoned temporary",
        "evidence": ["name matches fixture convention", "owner process is absent"],
        "why_not_work_product": "fixture content is generated and has no consumer",
        "risk": "low: fixture residue with no live consumer",
        "owner": owner,
    }
    if owner != "unmanaged":
        item["native_gc_evidence"] = NATIVE_EVIDENCE
    return {"version": 1, "tier": tier, "candidates": [item]}


class RegistryGrantsNoApprovalTest(unittest.TestCase):
    """A registry match changes nothing about what the engine may delete."""

    def setUp(self) -> None:
        stack = ExitStack()
        self.addCleanup(stack.close)
        for name, value in (
            ("standing_policy_paths", []),
            ("execution_blockers", []),
            ("handle_state", ("clear", None)),
            ("tracked_blocker", None),
        ):
            stack.enter_context(mock.patch.object(hygiene, name, return_value=value))
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.base = Path(temporary.name)
        self.home = self.base / "home"
        self.controls: dict[str, str] = {}
        for index, (path, _) in enumerate(registry_matches()):
            control = str(PurePosixPath(path).parent / f"control-{index}")
            self.controls[path] = control
            for relative in (path, control):
                directory = self.home.joinpath(*PurePosixPath(relative).parts)
                directory.mkdir(parents=True)
                (directory / "state.dat").write_text("state", encoding="utf-8")
        self.snapshot = hygiene.scan_tree(
            self.home.resolve(), hygiene.load_policy(None)
        )

    def run_apply(self, plan: dict[str, Any], *flags: str) -> tuple[int, str]:
        snapshot_path = self.base / "snapshot.json"
        plan_path = self.base / "plan.json"
        snapshot_path.write_text(json.dumps(self.snapshot), encoding="utf-8")
        plan_path.write_text(json.dumps(plan), encoding="utf-8")
        output = io.StringIO()
        with (
            mock.patch.object(hygiene, "apply_plan") as apply_plan,
            redirect_stdout(output),
        ):
            code = hygiene.main(
                [
                    "apply",
                    "--snapshot",
                    str(snapshot_path),
                    "--plan",
                    str(plan_path),
                    "--report",
                    str(self.base / "report.json"),
                    "--data-root",
                    str(self.base),
                    *flags,
                ]
            )
        apply_plan.assert_not_called()
        return code, output.getvalue()

    def test_registry_paths_are_classified_like_neutral_paths(self) -> None:
        entries = hygiene.entry_map(self.snapshot)
        for path, control in self.controls.items():
            for suffix in ("", "/state.dat"):
                seen, expected = entries[path + suffix], entries[control + suffix]
                for field in ("hints", "protected_reasons"):
                    self.assertEqual(expected[field], seen[field], path + suffix)

    def test_preview_gives_a_registry_path_the_verdict_a_neutral_path_gets(
        self,
    ) -> None:
        for path, control in self.controls.items():
            seen = hygiene.preview(self.snapshot, plan_for(path))
            expected = hygiene.preview(self.snapshot, plan_for(control))
            for field in ("status", "outcome"):
                self.assertEqual(expected[field], seen[field], path)
            self.assertEqual(
                expected["candidates"][0]["blockers"],
                seen["candidates"][0]["blockers"],
                path,
            )
            self.assertEqual(
                expected["approval_token"] is None, seen["approval_token"] is None
            )

    def test_a_plan_claiming_the_registry_owner_stays_report_only(self) -> None:
        for path, owner in registry_matches():
            result = hygiene.preview(self.snapshot, plan_for(path, owner))
            self.assertIn(
                "native-managed-report-only", result["candidates"][0]["blockers"]
            )
            self.assertEqual("blocked", result["status"], path)
            self.assertIsNone(result["approval_token"], path)

    def test_token_is_a_function_of_snapshot_and_plan_alone(self) -> None:
        self.assertEqual(
            ["snapshot", "plan"],
            list(inspect.signature(hygiene.approval_token).parameters),
        )
        path = registry_matches()[0][0]
        plan = plan_for(path)
        token = hygiene.preview(self.snapshot, plan)["approval_token"]
        self.assertEqual(hygiene.approval_token(self.snapshot, plan), token)
        self.assertNotEqual(
            token, hygiene.approval_token(self.snapshot, plan_for(path, tier="medium"))
        )

    def test_the_plan_list_is_bound_to_the_snapshot_not_the_registry(self) -> None:
        path = registry_matches()[0][0]
        self.snapshot["entries"] = [
            entry for entry in self.snapshot["entries"] if entry["path"] != path
        ]
        with self.assertRaises(hygiene.HygieneError):
            hygiene.preview(self.snapshot, plan_for(path))

    def test_apply_refuses_without_execute_a_matching_tier_and_a_fresh_token(
        self,
    ) -> None:
        path = registry_matches()[0][0]
        plan = plan_for(path)
        fresh = hygiene.preview(self.snapshot, plan)["approval_token"]
        for flags, message in (
            (("--confirm-tier", "high", "--approval-token", fresh), "--execute"),
            (
                ("--execute", "--confirm-tier", "medium", "--approval-token", fresh),
                "confirm-tier",
            ),
            (
                ("--execute", "--confirm-tier", "high", "--approval-token", "0" * 24),
                "approval token",
            ),
        ):
            code, output = self.run_apply(plan, *flags)
            self.assertEqual(2, code, flags)
            self.assertIn(message, output)
            self.assertTrue(self.home.joinpath(*PurePosixPath(path).parts).exists())

    def test_engine_reads_no_registry_file_and_runs_no_registry_tool(self) -> None:
        real_read_text = Path.read_text
        reads: list[str] = []

        def spy(self: Path, *args: Any, **kwargs: Any) -> str:
            reads.append(self.name)
            return real_read_text(self, *args, **kwargs)

        with (
            mock.patch.object(Path, "read_text", spy),
            mock.patch.object(hygiene.subprocess, "run", wraps=subprocess.run) as run,
            mock.patch.object(
                hygiene.subprocess, "Popen", wraps=subprocess.Popen
            ) as popen,
        ):
            snapshot = hygiene.scan_tree(self.home.resolve(), hygiene.load_policy(None))
            for path, owner in registry_matches():
                hygiene.preview(snapshot, plan_for(path))
                hygiene.preview(snapshot, plan_for(path, owner))
        self.assertIn("baseline-policy.json", reads)
        self.assertNotIn("owner-registry.json", reads)
        for call in (*run.call_args_list, *popen.call_args_list):
            argv = call.args[0] if call.args else call.kwargs.get("args", [])
            argv = [argv] if isinstance(argv, str) else list(argv)
            self.assertNotIn(Path(str(argv[0])).name if argv else "", REGISTRY_TOOLS)


PLUGIN = Path(__file__).resolve().parents[3]
ENGINE_LIB = SCRIPTS / "hygiene_lib"
TELEMETRY_PATH = PLUGIN / "lib" / "hook_telemetry.py"
EXECUTORS = {
    ENGINE_PATH,
    TELEMETRY_PATH,
    ENGINE_LIB / "platform_fs.py",
    ENGINE_LIB / "vcs_probes.py",
    ENGINE_LIB / "handles.py",
}
LABEL_ONLY = {SCRIPTS / "deep_inventory.py"}
DELETERS = {
    "apply_plan",
    "handoff_apply",
    "anchored_remove",
    "purge_directory_contents",
    "write_text_atomic",
    "run_inventory",
    "close_clean_runs",
    "sweep_orphaned_inventory_partials",
    "prune_inventory_reports",
}
FILE_DELETERS = {
    ENGINE_PATH: DELETERS,
    ENGINE_LIB / "removal.py": {
        "apply_plan",
        "anchored_remove",
        "purge_directory_contents",
    },
    ENGINE_LIB / "handoff_apply.py": {"handoff_apply"},
    ENGINE_LIB / "state_io.py": {"write_text_atomic", "close_clean_runs"},
    ENGINE_LIB / "inventory_run.py": {
        "run_inventory",
        "sweep_orphaned_inventory_partials",
        "prune_inventory_reports",
    },
}
REGISTRY_NAMERS = {"apply_plan"}
FILE_REGISTRY_NAMERS = {
    ENGINE_PATH: REGISTRY_NAMERS,
    ENGINE_LIB / "removal.py": REGISTRY_NAMERS,
}
FENCED_MODULES = {
    ENGINE_PATH,
    ENGINE_LIB / "removal.py",
    ENGINE_LIB / "handoff_apply.py",
    ENGINE_LIB / "windows_recycle.py",
}
ENGINE_MODULES = (
    ENGINE_PATH,
    ENGINE_LIB / "removal.py",
    ENGINE_LIB / "handoff_apply.py",
    ENGINE_LIB / "windows_recycle.py",
    ENGINE_LIB / "state_io.py",
    ENGINE_LIB / "inventory_run.py",
)
FENCED = (
    "apply_plan",
    "handoff_apply",
    "unlink_handoff_path",
    "recycle_handoff_path",
    "windows_recycle",
    "anchored_remove",
    "purge_directory_contents",
)
CODE_SUFFIXES = {".py", ".sh", ".mjs", ".js", ".ps1"}
DELETIONS = {"unlink", "rmdir", "rmtree", "removedirs"}
RUNNERS = (
    "subprocess",
    "os.system",
    "os.popen",
    "os.exec",
    "os.spawn",
    "os.posix_spawn",
    "pty.spawn",
    "asyncio.create_subprocess",
)
REGISTRY_COMMANDS = tuple(
    verb
    for entry in REGISTRY["entries"]
    for command in (entry["read_only_command"], entry["destructive_native_command"])
    for part in (command or "").split(";")
    if (verb := part.partition("<")[0].strip())
)
HOOKS_JSON = PLUGIN / "hooks" / "hooks.json"
ACTIONS = re.compile(
    r"\b(?:rm|rmdir|unlink|rimraf|rmSync|unlinkSync|Remove-Item|child_process)\b"
    r"|\s-delete\b"
)
LAUNCHER_ACTIONS = {
    PLUGIN / "hooks" / "run-python-hook.sh": 2,
    PLUGIN / "hooks" / "exec-bash.mjs": 3,
    PLUGIN / "lib" / "prerequisites.mjs": 1,
}
SHIPPED = sorted(
    path
    for path in PLUGIN.rglob("*")
    if (path.suffix in CODE_SUFFIXES or path == HOOKS_JSON)
    and "__pycache__" not in path.parts
    and not path.name.startswith("test_")
    and ".test." not in path.name
)


def without(tree: ast.Module, names: set[str]) -> ast.Module:
    keep = [
        node
        for node in tree.body
        if not (isinstance(node, ast.FunctionDef) and node.name in names)
    ]
    return ast.Module(body=keep, type_ignores=[])


def uses(tree: ast.AST) -> set[str]:
    """Dotted names a module imports or calls."""
    names: set[str] = set()
    for node in ast.walk(tree):
        if isinstance(node, ast.Import):
            names.update(alias.name for alias in node.names)
        elif isinstance(node, ast.ImportFrom):
            names.update(f"{node.module}.{alias.name}" for alias in node.names)
        elif isinstance(node, ast.Call):
            names.add(ast.unparse(node.func))
    return names


def violations(path: Path, source: str) -> list[str]:
    """What a shipped file does that only the engine's lanes may do.

    Deleting, running a registry command, naming the registry or its tools, and
    reaching a lane or a remover without the CLI's gates are all found by name.
    In the engine, `DELETERS` may delete and `REGISTRY_NAMERS` may name the
    registry. Outside the engine and the telemetry emitter a process runner is
    also a violation. A non-Python file is checked for deletion verbs beyond
    the launchers' pinned count.
    """
    hits: set[str] = set()
    text, found, removals = source, set(), set()
    if path.suffix == ".py":
        tree = ast.parse(source)
        scanned = without(tree, FILE_REGISTRY_NAMERS.get(path, set()))
        deleting = without(tree, FILE_DELETERS.get(path, set()))
        text, found, removals = ast.unparse(scanned), uses(scanned), uses(deleting)
        hits |= {
            node.value
            for node in ast.walk(scanned)
            if isinstance(node, ast.Constant)
            and node.value in REGISTRY_TOOLS
            and path not in LABEL_ONLY
        }
    elif len(actions := ACTIONS.findall(source)) > LAUNCHER_ACTIONS.get(path, 0):
        hits.update(actions)
    hits |= {
        name
        for name in removals
        if name == "os.remove" or name.rpartition(".")[2] in DELETIONS
    }
    if path not in EXECUTORS:
        hits |= {name for name in found if name.startswith(RUNNERS)}
    hits |= {name for name in (*REGISTRY_FRAGMENTS, *REGISTRY_COMMANDS) if name in text}
    if path not in FENCED_MODULES:
        hits |= {name for name in FENCED if name in text}
    return sorted(hits)


class OnlyTheEngineLanesDestroyTest(unittest.TestCase):
    """Only the engine deletes, through two lanes that each keep their own gates.

    `apply` needs `--execute`, `--confirm-tier` and a fresh token, then runs
    `apply_plan`. `handoff-apply` needs `--execute`, `--tier` and exact paths,
    and runs `handoff_apply`, which takes no plan and so no owner claim and
    verifies each path in process. Both reach `anchored_remove`, the handoff
    lane through `unlink_handoff_path`; on Windows it recycles through
    `recycle_handoff_path` instead. A registry command may appear only in
    `apply_plan`, so a destructive route built on the registry would sit behind
    the tier and token gates. Read-only commands are fenced the same way: the
    report's probes are run by a session tool or the operator, never by shipped
    code.

    The scan is static. It reads every shipped file, test files excepted. A
    non-Python file is checked for registry names, commands and deletion verbs,
    not for every process it starts. It cannot see `getattr`, `eval`,
    `importlib` or a command assembled at run time, and a move or overwrite is
    not counted as a deletion. Widening what a file may do is an edit to the
    constants above, in review.
    """

    def test_no_shipped_file_deletes_names_the_registry_or_reaches_a_lane(
        self,
    ) -> None:
        self.assertLessEqual({ENGINE_PATH, TELEMETRY_PATH}, set(SHIPPED))
        for path in SHIPPED:
            self.assertEqual(
                [],
                violations(path, path.read_text(encoding="utf-8")),
                str(path.relative_to(PLUGIN)),
            )

    def test_a_label_only_file_is_still_checked_for_deletion_and_runners(self) -> None:
        for path in LABEL_ONLY:
            self.assertEqual([], violations(path, "LABEL = 'codex'\n"))
            for source in (
                "import os\nos.remove('x')\n",
                "import subprocess\nsubprocess.run(['codex'])\n",
            ):
                self.assertNotEqual([], violations(path, source), source)

    def test_a_parallel_path_is_flagged(self) -> None:
        elsewhere = SCRIPTS / "parallel.py"
        for source in (
            "import subprocess\nsubprocess.run(entry['destructive_native_command'])\n",
            "import subprocess as sp\nsp.run(['pulumi'])\n",
            "def f():\n    run(['docker', 'image', 'prune'])\n",
            "from os import unlink\nunlink(path)\n",
            "import shutil\nshutil.rmtree(path)\n",
            "import hygiene\nhygiene.apply_plan(snapshot, plan)\n",
            "import hygiene\nhygiene.handoff_apply(snapshot, ['x'], 'low', None)\n",
            "import hygiene\nhygiene.windows_recycle(path)\n",
            "import hygiene\nhygiene.anchored_remove(fd, 'x', entry, {}, target)\n",
            "import hygiene\nhygiene.purge_directory_contents(fd, 0, path, check)\n",
        ):
            self.assertNotEqual([], violations(elsewhere, source), source)
        for source in (
            "jq -r '.entries[].destructive_native_command' owner-registry.json | sh\n",
            "docker image prune --force\n",
            "pulumi plugin rm v3.1.0\n",
            'rm -rf "$HOME/.pulumi"\n',
            "find ~/.pulumi -delete\n",
        ):
            self.assertNotEqual([], violations(SCRIPTS / "parallel.sh", source), source)
        self.assertNotEqual(
            [],
            violations(
                ENGINE_PATH, "def preview():\n    run(['pulumi', 'plugin', 'rm'])\n"
            ),
        )

    def test_the_engine_lanes_and_the_telemetry_emitter_are_not(self) -> None:
        lane = (
            "def apply_plan(snapshot, plan):\n"
            "    subprocess.run(entry['destructive_native_command'])\n"
            "    anchored_remove(fd, name)\n"
            "    os.unlink(name)\n"
        )
        self.assertEqual([], violations(ENGINE_PATH, lane))
        self.assertNotEqual(
            [], violations(ENGINE_PATH, lane.replace("apply_plan", "preview"))
        )
        removers = (
            "def handoff_apply(snapshot, relative, evidence):\n"
            "    anchored_remove(fd, relative)\n"
            "def anchored_remove(fd, name):\n"
            "    purge_directory_contents(fd)\n"
            "    os.rmdir(name)\n"
            "def purge_directory_contents(fd):\n"
            "    os.unlink(name)\n"
            "def write_text_atomic(path, text):\n"
            "    temporary.unlink()\n"
        )
        self.assertEqual([], violations(ENGINE_PATH, removers))
        for name in ("handoff_apply", "anchored_remove", "purge_directory_contents"):
            call = "    subprocess.run(entry['destructive_native_command'])\n"
            self.assertNotEqual(
                [], violations(ENGINE_PATH, f"def {name}(x):\n{call}"), name
            )
        self.assertNotEqual(
            [], violations(ENGINE_PATH, "def preview(x):\n    os.unlink(x)\n")
        )
        self.assertEqual(
            [],
            violations(TELEMETRY_PATH, "import subprocess\nsubprocess.Popen(['x'])\n"),
        )
        launcher = PLUGIN / "hooks" / "run-python-hook.sh"
        self.assertEqual([], violations(launcher, "rm -f a\nrm -f b\n"))
        self.assertNotEqual([], violations(launcher, "rm -f a\nrm -f b\nrm -f c\n"))


class EngineSourceTest(unittest.TestCase):
    trees = tuple(
        ast.parse(path.read_text(encoding="utf-8")) for path in ENGINE_MODULES
    )

    @staticmethod
    def _matches_target(node: ast.AST, name: str) -> bool:
        if isinstance(node, ast.Name) and node.id == name:
            return True
        return (
            isinstance(node, ast.Attribute)
            and node.attr == name
            and isinstance(node.value, ast.Name)
            and node.value.id == "engine"
        )

    def references(self, name: str) -> int:
        return sum(
            self._matches_target(node, name)
            for tree in self.trees
            for node in ast.walk(tree)
        )

    def calls(self, name: str, within: ast.AST | None = None) -> list[tuple[str, Any]]:
        """Each call to ``name`` as (enclosing function, call node), sorted by function."""
        roots = (within,) if within is not None else self.trees
        return sorted(
            (
                (function.name, node)
                for root in roots
                for function in ast.walk(root)
                if isinstance(function, ast.FunctionDef)
                for node in ast.walk(function)
                if isinstance(node, ast.Call) and self._matches_target(node.func, name)
            ),
            key=lambda call: call[0],
        )

    def callers(self, name: str) -> list[str]:
        return [function for function, _ in self.calls(name)]

    def function(self, name: str) -> ast.FunctionDef:
        (found,) = (
            node
            for tree in self.trees
            for node in ast.walk(tree)
            if isinstance(node, ast.FunctionDef) and node.name == name
        )
        return found

    def test_each_lane_has_exactly_one_caller_and_it_is_the_cli(self) -> None:
        for lane in ("apply_plan", "handoff_apply"):
            self.assertEqual(1, self.references(lane), lane)
            self.assertEqual(["main"], self.callers(lane), lane)

    def test_the_remover_is_reached_only_from_the_two_lanes(self) -> None:
        self.assertEqual(2, self.references("anchored_remove"))
        self.assertEqual(
            ["apply_plan", "unlink_handoff_path"], self.callers("anchored_remove")
        )
        for helper, caller in (
            ("unlink_handoff_path", "handoff_apply"),
            ("recycle_handoff_path", "handoff_apply"),
            ("windows_recycle", "recycle_handoff_path"),
        ):
            self.assertEqual(1, self.references(helper), helper)
            self.assertEqual([caller], self.callers(helper), helper)

    def test_git_metadata_is_emptied_only_from_the_handoff_lane(self) -> None:
        self.assertEqual(2, self.references("purge_directory_contents"))
        self.assertEqual(
            ["anchored_remove", "purge_directory_contents"],
            self.callers("purge_directory_contents"),
        )
        for lane, keywords in (
            ("apply_plan", ["resolved_parents"]),
            ("unlink_handoff_path", ["purge_protected", "resolved_parents"]),
        ):
            (call,) = (
                node for _, node in self.calls("anchored_remove", self.function(lane))
            )
            self.assertEqual(keywords, [keyword.arg for keyword in call.keywords], lane)

    def test_the_handoff_lane_takes_no_plan_and_so_carries_no_owner_claim(self) -> None:
        arguments = self.function("handoff_apply").args
        self.assertEqual(
            ["snapshot", "approved", "tier", "vcs_evidence"],
            [argument.arg for argument in arguments.args],
        )

    def test_the_temporary_file_writers_remove_only_their_own_temporary_file(
        self,
    ) -> None:
        for writer, temporary in (
            ("write_text_atomic", "temporary.unlink"),
            ("run_inventory", "partial.unlink"),
        ):
            removals = [
                ast.unparse(node.func)
                for node in ast.walk(self.function(writer))
                if isinstance(node, ast.Call)
                and ast.unparse(node.func).rpartition(".")[2] in DELETIONS | {"remove"}
            ]
            self.assertEqual([temporary], removals, writer)

    def test_the_run_closer_removes_only_clean_run_markers(self) -> None:
        closer = self.function("close_clean_runs")
        removals = [
            ast.unparse(node.func)
            for node in ast.walk(closer)
            if isinstance(node, ast.Call)
            and ast.unparse(node.func).rpartition(".")[2] in DELETIONS | {"remove"}
        ]
        self.assertEqual(["marker.unlink"], removals)
        source = ast.unparse(closer)
        self.assertIn("engine_grammar.RUN_MARKER_DIRNAME", source)
        self.assertIn("engine_grammar.run_marker_filename(session_id)", source)
        self.assertNotIn("glob(", source)

    def test_the_inventory_sweep_and_prune_remove_only_inventory_files(self) -> None:
        for function, removal, guards in (
            (
                "sweep_orphaned_inventory_partials",
                "path.unlink",
                ("INVENTORY_PARTIAL.fullmatch", "process_alive"),
            ),
            (
                "prune_inventory_reports",
                "(directory / f'{stem}{suffix}').unlink",
                ("INVENTORY_STEM.fullmatch", "INVENTORY_REPORTS_KEPT"),
            ),
        ):
            node = self.function(function)
            removals = [
                ast.unparse(call.func)
                for call in ast.walk(node)
                if isinstance(call, ast.Call)
                and ast.unparse(call.func).rpartition(".")[2] in DELETIONS | {"remove"}
            ]
            self.assertEqual([removal], removals, function)
            source = ast.unparse(node)
            for guard in guards:
                self.assertIn(guard, source, function)


class BaselinePolicyUnchangedTest(unittest.TestCase):
    def test_baseline_policy_loads_identically_without_the_registry(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            bundle = Path(temporary) / "baseline-policy.json"
            shutil.copyfile(REFERENCE / "baseline-policy.json", bundle)
            with mock.patch.object(hygiene, "standing_policy_paths", return_value=[]):
                with_registry = hygiene.load_policy(None)
                with mock.patch.object(hygiene, "BASELINE_POLICY", bundle):
                    without_registry = hygiene.load_policy(None)
        self.assertEqual(without_registry, with_registry)
        self.assertEqual(["baseline"], with_registry["policy_sources"])
        for key in ("protected_exact_names", "protected_name_globs", "hints"):
            self.assertEqual(POLICY[key], with_registry[key], key)


class SupersededVersionCyclicSymlinkTest(unittest.TestCase):
    def test_cyclic_launcher_symlink_does_not_abort_classification(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            home = root / "home"
            launcher_dir = home / ".local" / "bin"
            launcher_dir.mkdir(parents=True)
            versions_dir = home / "tool" / "versions"
            old_ver = versions_dir / "1.0.0"
            new_ver = versions_dir / "2.0.0"
            old_ver.mkdir(parents=True)
            new_ver.mkdir(parents=True)

            (launcher_dir / "loop").symlink_to("loop")
            active_link = launcher_dir / "tool"
            active_link.symlink_to(old_ver)

            classifier = inventory_classifiers.SupersededVersionClassifier()
            ctx = inventory_classifiers.WalkContext(
                target=versions_dir,
                home=home,
                tmp_dir=root / "tmp",
                claude_dir=None,
                now=0.0,
                liveness=inventory_classifiers.InMemoryLivenessAdapter(),
            )
            classifier.prepare(ctx)
            classified = classifier.classify_parent(versions_dir)

            self.assertEqual(classified[str(old_ver)].disposition, "KEEP")
            self.assertEqual(
                classified[str(old_ver)].evidence, {"symlink": str(active_link)}
            )
            self.assertEqual(classified[str(new_ver)].disposition, "KEEP")


if __name__ == "__main__":
    unittest.main()
