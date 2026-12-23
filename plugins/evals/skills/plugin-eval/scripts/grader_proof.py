"""Whether a case's change is a deterministic grader edit its recorded samples already prove, so
select-cases runs no agent for it. Every doubt answers no, which keeps the run required.
Python 3.8+, standard library only.
"""

from __future__ import annotations

import importlib.util
import json
import re
import shutil
import sys
import tempfile
from pathlib import Path
from typing import Any

HERE = Path(__file__).resolve().parent
VALIDATE_CASES_PY = HERE.parents[1] / "validate" / "scripts" / "validate-cases.py"


def _load_module(name: str, path: Path) -> Any:
    if name in sys.modules:
        return sys.modules[name]
    spec = importlib.util.spec_from_file_location(name, path)
    if spec is None or spec.loader is None:
        raise ImportError(f"cannot load {path}")
    module = importlib.util.module_from_spec(spec)
    sys.modules[spec.name] = module
    spec.loader.exec_module(module)
    return module


select_mapping = _load_module("evals_select_mapping", HERE / "select_mapping.py")
validate_cases = _load_module("evals_validate_cases", VALIDATE_CASES_PY)
eval_visibility = _load_module("evals_eval_visibility", HERE / "eval_visibility.py")

GRADER_SOURCE_RE = re.compile(r"case\.yaml|matchers\.json|graders/[^/]+\.md")
SAMPLE_RE = re.compile(r"samples/[^/]+\.json")
VERDICT_FIELDS = frozenset(
    [
        "pattern",
        "flags",
        "match",
        "tool",
        "input_match",
        "min",
        "max",
        "before",
        "after",
        "path",
        "exists",
    ]
)


class UnprovenError(Exception):
    """The samples do not settle the change."""


def _require(condition: object) -> None:
    if not condition:
        raise UnprovenError


def _changed_paths(repo_root: str, merge_base: str, plugins: list[str]) -> list[str]:
    done = select_mapping._git(
        repo_root,
        "diff",
        "--no-renames",
        "--name-only",
        "-z",
        merge_base,
        "HEAD",
        "--",
        *[f"plugins/{plugin}" for plugin in plugins],
    )
    _require(done.returncode == 0)
    return [path for path in done.stdout.split("\0") if path]


def _changed_grader_sources(
    repo_root: str, merge_base: str, case: Any, suite_cases: list[Any]
) -> list[str]:
    """The case's changed grader files, when the plugin and its siblings changed nothing but case
    folders and this case nothing but graders and samples."""
    others = tuple(c.rel_dir + "/" for c in suite_cases if c.rel_dir != case.rel_dir)
    prefix = case.rel_dir + "/"
    sources = []
    for path in _changed_paths(
        repo_root, merge_base, [case.plugin, *sorted(case.siblings)]
    ):
        if not path.startswith(prefix):
            _require(path.startswith(others))
            continue
        inner = path[len(prefix) :]
        if GRADER_SOURCE_RE.fullmatch(inner):
            sources.append(path)
        else:
            _require(SAMPLE_RE.fullmatch(inner))
    return sources


def _read_case(case_dir: Path) -> tuple[Any, dict[str, Any]]:
    """The case.yaml without its graders, and every grader's options by name."""
    yaml_path = case_dir / "case.yaml"
    data = None
    if yaml_path.is_file():
        data = validate_cases.parse_yaml(validate_cases.read_text(str(yaml_path)))
        _require(isinstance(data, dict))
    findings: list[Any] = []
    graders = validate_cases.collect_graders(
        str(case_dir), case_dir.name, data, findings
    )
    _require(not findings and all(isinstance(item[1], dict) for item in graders))
    by_name = {name: options for name, options, _ in graders}
    _require(len(by_name) == len(graders))
    rest = {k: v for k, v in data.items() if k != "graders"} if data else data
    return rest, by_name


def _write_base_case(repo_root: str, merge_base: str, rel_dir: str, out: Path) -> None:
    listed = select_mapping._git(
        repo_root, "ls-tree", "-r", "-z", "--name-only", merge_base, "--", rel_dir + "/"
    )
    _require(listed.returncode == 0)
    for path in filter(None, listed.stdout.split("\0")):
        inner = path[len(rel_dir) + 1 :]
        if not (GRADER_SOURCE_RE.fullmatch(inner) or SAMPLE_RE.fullmatch(inner)):
            continue
        text = select_mapping.git_show(repo_root, merge_base, path)
        _require(text is not None)
        target = out / inner
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_text(text, encoding="utf-8")


def _same_except_verdict(old: dict[str, Any], new: dict[str, Any]) -> bool:
    """Only fields that decide pass or fail on given text differ. A target, a weight, an arm and a
    Skill tool decide what is read or scored, which no sample shows."""

    def fixed(options: dict[str, Any]) -> dict[str, Any]:
        kept = {k: v for k, v in options.items() if k not in VERDICT_FIELDS}
        return {**kept, "skill tool": options.get("tool") == "Skill"}

    return fixed(old) == fixed(new)


def _findings(name: str, options: dict[str, Any], data: dict[str, Any]) -> list[Any]:
    """What the offline grader check reports for one grader on `data`: under JavaScript for a
    regex, the engine a real run uses, and otherwise under the check's own Python."""
    kind = options["type"]
    found: list[Any] = []
    if kind == "tool_order":
        specs = (options.get("before"), options.get("after"))
        _require(not any(isinstance(s, dict) and s.get("input_match") for s in specs))
    if kind != "regex" and not options.get("input_match"):
        validate_cases.run_samples("", name, options, data, found)
        return found
    jobs = validate_cases.js_jobs("", [(name, options, name)], {name: (name, data)})
    _require(jobs and any(shutil.which(e) for e in validate_cases.JS_ENGINES))
    validate_cases.check_js_engine(jobs, found)
    return found


def _samples(case_dir: Path) -> dict[str, Any]:
    findings: list[Any] = []
    loaded = validate_cases.load_samples(str(case_dir), "", findings)
    _require(not findings)
    return {name: data for name, (_, data) in loaded.items()}


def _keeps_answers(old: dict[str, Any], new: dict[str, Any]) -> bool:
    def answers(data: dict[str, Any], key: str) -> list[str]:
        return [
            json.dumps(item["answer"], sort_keys=True) for item in data.get(key) or []
        ]

    return all(
        set(answers(old, key)) <= set(answers(new, key))
        for key in validate_cases.SAMPLE_KEYS
    )


def _require_proof(
    name: str, old: dict[str, Any], new: dict[str, Any], data: dict[str, Any]
) -> None:
    """The new grader sorts every sample, at least one of each label, and the old one does not."""
    _require(old.get("type") == new.get("type"))
    _require(new.get("type") in validate_cases.DETERMINISTIC_TYPES)
    _require(_same_except_verdict(old, new))
    clean: list[Any] = []
    validate_cases.run_samples("", name, new, data, clean)
    _require(not clean and not _findings(name, new, data))
    was = _findings(name, old, data)
    _require(was and all(finding.level == "FAIL" for finding in was))


def _prove(
    repo_root: str, merge_base: str, eval_abs: str, case: Any, suite_cases: list[Any]
) -> None:
    sources = _changed_grader_sources(repo_root, merge_base, case, suite_cases)
    _require(sources)
    for path in sources:
        _require(
            eval_visibility.case_file_hidden(
                eval_abs, str(Path(repo_root) / path), [case]
            )
        )
    case_dir = Path(case.abs_dir)
    with tempfile.TemporaryDirectory() as temp:
        base_dir = Path(temp) / case_dir.name
        base_dir.mkdir()
        _write_base_case(repo_root, merge_base, case.rel_dir, base_dir)
        old_rest, old = _read_case(base_dir)
        old_samples = _samples(base_dir)
    new_rest, new = _read_case(case_dir)
    samples = _samples(case_dir)
    _require(old_rest == new_rest and old.keys() == new.keys())
    changed = [name for name in new if old[name] != new[name]]
    _require(changed)
    for name in changed:
        _require(name in samples)
        _require(_keeps_answers(old_samples.get(name, {}), samples[name]))
        _require_proof(name, old[name], new[name], samples[name])


def proven_by_samples(
    repo_root: str, merge_base: str, eval_abs: str, case: Any, suite_cases: list[Any]
) -> bool:
    """Whether `merge_base...HEAD` changes only deterministic graders of `case`, with the prompt,
    scaffold, tools and plugin text the same, and the recorded samples prove each change."""
    try:
        _prove(repo_root, merge_base, eval_abs, case, suite_cases)
    except (UnprovenError, validate_cases.ParseError, OSError, ValueError, TypeError):
        return False
    return True
