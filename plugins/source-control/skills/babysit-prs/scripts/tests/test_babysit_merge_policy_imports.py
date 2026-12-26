#!/usr/bin/env python3
# test-scope: plugins/source-control/skills/babysit-prs/scripts/*.py
from __future__ import annotations

import ast
import sys
import unittest
from pathlib import Path
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

import babysit_merge_policy_gh as _policy_gh
import babysit_merge_policy_types as _policy_types

SCRIPTS_DIR = Path(__file__).resolve().parent.parent

FACADE_MODULE = "babysit_merge_policy"
GH_MODULE = "babysit_merge_policy_gh"
TYPES_MODULE = "babysit_merge_policy_types"
MODELS_MODULE = "babysit_merge_policy_models"

MIGRATED_MODULES: frozenset[str] = frozenset(
    {
        TYPES_MODULE,
        MODELS_MODULE,
        GH_MODULE,
        "babysit_merge_policy_yaml",
        "babysit_merge_policy_carry",
        "babysit_merge_policy_notices",
        "babysit_merge_policy_standards",
        "babysit_merge_policy_green_main",
        "babysit_merge_policy_lift",
        "babysit_check_inputs",
        "babysit_postmerge_suites",
    }
)

ACYCLIC_MODULES: frozenset[str] = frozenset(
    {
        TYPES_MODULE,
        MODELS_MODULE,
        GH_MODULE,
        "babysit_merge_policy_yaml",
        "babysit_merge_policy_carry",
        "babysit_merge_policy_notices",
        "babysit_merge_policy_standards",
        "babysit_check_inputs",
    }
)

GH_ALLOWED_POLICY_IMPORTS: frozenset[str] = frozenset({TYPES_MODULE, MODELS_MODULE})


def _parse_module(module_name: str) -> ast.Module:
    path = SCRIPTS_DIR / f"{module_name}.py"
    return ast.parse(path.read_text(encoding="utf-8"), filename=str(path))


def _is_type_checking_guard(node: ast.If) -> bool:
    test = node.test
    if isinstance(test, ast.Name) and test.id == "TYPE_CHECKING":
        return True
    return (
        isinstance(test, ast.Attribute)
        and test.attr == "TYPE_CHECKING"
        and isinstance(test.value, ast.Name)
    )


def _walk_runtime(node: ast.AST) -> list[ast.AST]:
    collected: list[ast.AST] = []
    stack: list[ast.AST] = [node]
    while stack:
        current = stack.pop()
        collected.append(current)
        if isinstance(current, ast.If) and _is_type_checking_guard(current):
            stack.extend(current.orelse)
            continue
        stack.extend(ast.iter_child_nodes(current))
    return collected


def _all_imports(tree: ast.Module) -> set[str]:
    found: set[str] = set()
    for node in _walk_runtime(tree):
        if isinstance(node, ast.Import):
            for alias in node.names:
                found.add(alias.name.split(".", 1)[0])
        elif isinstance(node, ast.ImportFrom) and node.module:
            found.add(node.module.split(".", 1)[0])
    return found


def _function_level_imports(tree: ast.Module) -> set[str]:
    found: set[str] = set()
    for node in _walk_runtime(tree):
        if isinstance(node, (ast.FunctionDef, ast.AsyncFunctionDef)):
            for inner in _walk_runtime(node):
                if isinstance(inner, ast.Import):
                    for alias in inner.names:
                        found.add(alias.name.split(".", 1)[0])
                elif isinstance(inner, ast.ImportFrom) and inner.module:
                    found.add(inner.module.split(".", 1)[0])
    return found


def _is_policy_module(name: str) -> bool:
    return name == FACADE_MODULE or name.startswith("babysit_merge_policy_")


def _cycle_containing(graph: dict[str, set[str]], target: str) -> list[str]:
    visited: set[str] = set()
    stack: list[str] = []

    def dfs(node: str) -> list[str]:
        stack.append(node)
        for nxt in sorted(graph.get(node, ())):
            if nxt == target:
                return [*stack, target]
            if nxt in graph and nxt not in visited:
                visited.add(nxt)
                found = dfs(nxt)
                if found:
                    return found
        stack.pop()
        return []

    return dfs(target)


def _find_cycle(graph: dict[str, set[str]], start_nodes: frozenset[str]) -> list[str]:
    for node in sorted(start_nodes):
        cycle = _cycle_containing(graph, node)
        if cycle:
            return cycle
    return []


def _private_gh_uses(path: Path) -> list[str]:
    tree = ast.parse(path.read_text(encoding="utf-8"), filename=str(path))
    gh_aliases: set[str] = set()
    violations: list[str] = []
    for node in ast.walk(tree):
        if isinstance(node, ast.Import):
            gh_aliases.update(
                alias.asname or alias.name
                for alias in node.names
                if alias.name == GH_MODULE
            )
        elif isinstance(node, ast.ImportFrom) and node.module == GH_MODULE:
            violations.extend(
                f"{path.name}: imports {alias.name}"
                for alias in node.names
                if alias.name.startswith("_")
            )
    if not gh_aliases:
        return violations
    violations.extend(
        f"{path.name}:{node.lineno}: {node.value.id}.{node.attr}"
        for node in ast.walk(tree)
        if isinstance(node, ast.Attribute)
        and isinstance(node.value, ast.Name)
        and node.value.id in gh_aliases
        and node.attr.startswith("_")
    )
    return violations


class TestBabysitMergePolicyImports(unittest.TestCase):
    def test_gh_layer_imports_only_leaf_policy_modules(self) -> None:
        imports = _all_imports(_parse_module(GH_MODULE))
        policy_imports = {m for m in imports if _is_policy_module(m)}
        disallowed = policy_imports - GH_ALLOWED_POLICY_IMPORTS
        self.assertEqual(
            disallowed,
            set(),
            f"{GH_MODULE} must only import leaf policy modules ({sorted(GH_ALLOWED_POLICY_IMPORTS)}), "
            f"found: {sorted(disallowed)}",
        )

    def test_types_module_imports_no_policy_module_anywhere(self) -> None:
        tree = _parse_module(TYPES_MODULE)
        all_policy = {m for m in _all_imports(tree) if _is_policy_module(m)}
        func_policy = {m for m in _function_level_imports(tree) if _is_policy_module(m)}
        self.assertEqual(
            all_policy, set(), f"{TYPES_MODULE} imports {sorted(all_policy)}"
        )
        self.assertEqual(
            func_policy,
            set(),
            f"{TYPES_MODULE} has function-level imports {sorted(func_policy)}",
        )

    def test_migrated_modules_never_import_facade(self) -> None:
        for mod in sorted(MIGRATED_MODULES):
            imports = _all_imports(_parse_module(mod))
            self.assertNotIn(
                FACADE_MODULE,
                imports,
                f"migrated module {mod} must not import facade {FACADE_MODULE}",
            )

    def test_migrated_modules_participate_in_no_import_cycle(self) -> None:
        local_modules = {p.stem for p in SCRIPTS_DIR.glob("*.py")}
        graph = {
            name: {m for m in _all_imports(_parse_module(name)) if m in local_modules}
            for name in sorted(local_modules)
        }
        cycle = _find_cycle(graph, ACYCLIC_MODULES)
        self.assertEqual(
            cycle,
            [],
            f"migrated module participates in an import cycle: {' -> '.join(cycle)}",
        )

    def test_siblings_never_call_private_names_on_gh_module(self) -> None:
        violations: list[str] = []
        for path in sorted(SCRIPTS_DIR.glob("*.py")):
            if path.stem != GH_MODULE:
                violations.extend(_private_gh_uses(path))
        self.assertEqual(
            violations,
            [],
            "sibling modules must call public names on babysit_merge_policy_gh:\n"
            + "\n".join(violations),
        )

    def test_unregistered_trusted_humans_loader_fails_closed(self) -> None:
        reader = _policy_gh.permission_reader("owner/repo")
        actor = {
            "__typename": "User",
            "login": "outside-writer",
            "databaseId": 99999,
            "authorAssociation": "COLLABORATOR",
        }

        def fake_get(endpoint: str) -> tuple[int, dict[str, str] | None]:
            if endpoint.endswith("/permission"):
                return (200, {"permission": "write"})
            return (404, None)

        with (
            mock.patch.object(_policy_gh, "_trusted_humans_loader", None),
            mock.patch.object(_policy_gh, "get", side_effect=fake_get),
        ):
            with self.assertRaises(_policy_types.PolicyReadError):
                _policy_gh.is_trusted_writer(actor, "outside-writer", reader)
            self.assertFalse(
                _policy_gh.is_human(
                    actor,
                    repo="owner/repo",
                    agent_identity=None,
                    permission=_policy_gh.permission_reader("owner/repo"),
                )
            )


if __name__ == "__main__":
    unittest.main()
