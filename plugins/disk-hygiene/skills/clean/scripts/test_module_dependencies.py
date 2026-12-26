# test-scope: plugins/disk-hygiene/skills/clean/scripts/hygiene.py plugins/disk-hygiene/skills/clean/scripts/hygiene_lib/*.py
from __future__ import annotations

import ast
import functools
import unittest
from collections.abc import Iterator
from pathlib import Path

SCRIPTS = Path(__file__).resolve().parent
ENGINE_LIB = SCRIPTS / "hygiene_lib"
PACKAGE = "hygiene_lib"

MIGRATED: dict[str, set[str]] = {
    "handles": {"constants", "platform_fs"},
    "plan_preview": {
        "constants",
        "handles",
        "plan_validation",
        "platform_fs",
        "policy_rules",
        "protection",
        "rollup",
        "root_children",
        "state_io",
        "vcs_probes",
    },
    "plan_validation": {"constants", "rollup", "state_io"},
    "platform_fs": {"constants"},
    "platform_probes": {"platform_fs"},
    "policy_rules": {"constants", "platform_fs", "state_io"},
    "protection": {"constants", "platform_fs", "policy_rules"},
    "rollup": {"constants", "platform_fs", "policy_rules"},
    "root_children": {"constants", "platform_fs", "policy_rules", "protection"},
    "state_io": {"constants", "platform_fs"},
    "vcs_probes": {"constants", "platform_fs", "platform_probes"},
}
NAMESPACE_LOOKUPS = {
    "__import__",
    "eval",
    "exec",
    "getattr",
    "globals",
    "importlib",
    "modules",
    "vars",
}


@functools.cache
def parse(path: Path) -> ast.Module:
    return ast.parse(path.read_text(encoding="utf-8"), filename=str(path))


def package_imports(tree: ast.Module) -> Iterator[tuple[str, str | None]]:
    for node in ast.walk(tree):
        if isinstance(node, ast.Import):
            for alias in node.names:
                root, _, module = alias.name.partition(".")
                if root in {PACKAGE, "hygiene"}:
                    yield module or root, None
        elif isinstance(node, ast.ImportFrom):
            source = node.module or ""
            root, _, module = source.partition(".")
            if node.level:
                root, module = PACKAGE, source
            if root == "hygiene":
                yield root, None
            elif root == PACKAGE:
                for alias in node.names:
                    yield (module, alias.name) if module else (alias.name, None)


def top_level_names(tree: ast.Module) -> set[str]:
    names: set[str] = set()
    for node in tree.body:
        if isinstance(node, (ast.FunctionDef, ast.AsyncFunctionDef, ast.ClassDef)):
            names.add(node.name)
        elif isinstance(node, (ast.Assign, ast.AnnAssign)):
            targets = node.targets if isinstance(node, ast.Assign) else [node.target]
            names.update(item.id for item in targets if isinstance(item, ast.Name))
    return names


def module_attributes(tree: ast.Module, modules: set[str]) -> Iterator[tuple[str, str]]:
    for node in ast.walk(tree):
        if (
            isinstance(node, ast.Attribute)
            and isinstance(node.value, ast.Name)
            and node.value.id in modules
        ):
            yield node.value.id, node.attr


def registered_exports() -> dict[str, set[str]]:
    exports: dict[str, set[str]] = {}
    for node in ast.walk(parse(ENGINE_LIB / "facade_exports.py")):
        if not isinstance(node, ast.Tuple) or len(node.elts) != 2:
            continue
        owner, names = node.elts
        if isinstance(owner, ast.Name) and isinstance(names, ast.Tuple):
            exports[owner.id] = {
                item.value
                for item in names.elts
                if isinstance(item, ast.Constant) and isinstance(item.value, str)
            }
    return exports


def uses_facade(tree: ast.Module) -> bool:
    for module, _ in package_imports(tree):
        if module in {"_runtime", "hygiene"}:
            return True
    return any(True for _ in module_attributes(tree, {"engine"}))


def find_cycle(graph: dict[str, set[str]]) -> list[str]:
    state: dict[str, int] = {}
    stack: list[str] = []

    def dfs(node: str) -> list[str]:
        state[node] = 1
        stack.append(node)
        for nxt in sorted(graph.get(node, ())):
            if nxt not in graph:
                continue
            nxt_state = state.get(nxt, 0)
            if nxt_state == 1:
                return [*stack[stack.index(nxt) :], nxt]
            if nxt_state == 0:
                found = dfs(nxt)
                if found:
                    return found
        stack.pop()
        state[node] = 2
        return []

    for node in sorted(graph):
        if state.get(node, 0) == 0:
            found = dfs(node)
            if found:
                return found
    return []


class MigratedModuleTests(unittest.TestCase):
    def test_each_migrated_module_imports_only_its_declared_modules(self) -> None:
        for name, declared in MIGRATED.items():
            with self.subTest(module=name):
                self.assertNotIn("_runtime", declared)
                tree = parse(ENGINE_LIB / f"{name}.py")
                self.assertEqual(
                    declared, {module for module, _ in package_imports(tree)}
                )

    def test_every_migrated_dependency_is_migrated_or_a_leaf_without_facade(
        self,
    ) -> None:
        for name, declared in MIGRATED.items():
            for dep in sorted(declared):
                with self.subTest(module=name, dependency=dep):
                    if dep in MIGRATED:
                        continue
                    tree = parse(ENGINE_LIB / f"{dep}.py")
                    self.assertFalse(
                        uses_facade(tree),
                        f"{name} imports non-migrated module {dep} that uses the facade",
                    )
                    self.assertEqual(
                        set(),
                        {module for module, _ in package_imports(tree)},
                        f"{name} imports non-migrated non-leaf module {dep}",
                    )
        self.assertEqual([], find_cycle(MIGRATED))

    def test_no_migrated_module_looks_a_name_up_in_a_namespace(self) -> None:
        for name in MIGRATED:
            with self.subTest(module=name):
                used: set[str] = set()
                for node in ast.walk(parse(ENGINE_LIB / f"{name}.py")):
                    if isinstance(node, ast.Name):
                        used.add(node.id)
                    elif isinstance(node, ast.Attribute):
                        used.add(node.attr)
                    elif isinstance(node, (ast.Import, ast.ImportFrom)):
                        used.update(alias.name.split(".")[0] for alias in node.names)
                self.assertEqual(set(), used & NAMESPACE_LOOKUPS)

    def test_every_name_a_migrated_module_takes_exists_in_its_owner(self) -> None:
        for name in MIGRATED:
            tree = parse(ENGINE_LIB / f"{name}.py")
            imports = list(package_imports(tree))
            whole = {module for module, symbol in imports if symbol is None}
            taken = [(module, symbol) for module, symbol in imports if symbol]
            taken.extend(module_attributes(tree, whole))
            self.assertTrue(taken, name)
            for module, symbol in taken:
                with self.subTest(module=name, imports=f"{module}.{symbol}"):
                    owner = parse(ENGINE_LIB / f"{module}.py")
                    self.assertIn(symbol, top_level_names(owner))

    def test_the_facade_lists_no_helper_only_migrated_modules_use(self) -> None:
        exports = registered_exports()
        self.assertIn("vcs_probes", exports)
        skipped = {*MIGRATED, "_runtime", "facade_exports"}
        used: set[str] = set()
        taken: set[str] = set()
        for name in MIGRATED:
            tree = parse(ENGINE_LIB / f"{name}.py")
            imports = list(package_imports(tree))
            whole = {module for module, symbol in imports if symbol is None}
            taken.update(symbol for _, symbol in imports if symbol)
            taken.update(symbol for _, symbol in module_attributes(tree, whole))
        for path in (SCRIPTS / "hygiene.py", *ENGINE_LIB.glob("*.py")):
            if path.stem in skipped:
                continue
            tree = parse(path)
            used.update(symbol for _, symbol in package_imports(tree) if symbol)
            used.update(symbol for _, symbol in module_attributes(tree, {"engine"}))
        for name in MIGRATED:
            with self.subTest(module=name):
                self.assertEqual(set(), exports.get(name, set()) - used)
        self.assertEqual(set(), taken & set().union(*exports.values()) - used)


if __name__ == "__main__":
    unittest.main()
