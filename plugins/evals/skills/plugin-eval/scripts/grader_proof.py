from __future__ import annotations

import json
import re
import tempfile
from pathlib import Path
from typing import Any

import eval_visibility
import select_mapping

validate_cases: Any = select_mapping.validate_cases
case_skills: Any = validate_cases.case_skills

CLAUDE_CODE_ENGINE = "bun"
GRADER_SOURCE_RE = re.compile(r"case\.yaml|matchers\.json|graders/[^/]+\.md")
SAMPLE_RE = re.compile(r"samples/[^/]+\.json")
VERDICT_FIELDS = {
    "regex": frozenset(["pattern", "flags", "match"]),
    "tool_used": frozenset(["input_match", "min", "max"]),
    "file_exists": frozenset(["path", "exists"]),
}


class UnprovenError(Exception):
    pass


def _require(condition: object) -> None:
    if not condition:
        raise UnprovenError


def _canonical(value: Any) -> str:
    return json.dumps(value, sort_keys=True)


def _changed_case_files(
    repo_root: str, merge_base: str, case: Any, suite_cases: list[Any]
) -> list[str]:
    plugins = [f"plugins/{name}" for name in (case.plugin, *sorted(case.siblings))]
    done = select_mapping.run_git(
        repo_root,
        "diff",
        "--no-renames",
        "--name-only",
        "-z",
        merge_base,
        "HEAD",
        "--",
        *plugins,
    )
    _require(done.returncode == 0)
    prefix = case.rel_dir + "/"
    others = tuple(c.rel_dir + "/" for c in suite_cases if c.rel_dir != case.rel_dir)
    changed: list[str] = []
    for path in filter(None, done.stdout.split("\0")):
        if path.startswith(prefix):
            inner = path[len(prefix) :]
            _require(GRADER_SOURCE_RE.fullmatch(inner) or SAMPLE_RE.fullmatch(inner))
            changed.append(inner)
        else:
            _require(path.startswith(others))
    return changed


def _write_base_case(repo_root: str, merge_base: str, rel_dir: str, out: Path) -> None:
    listed = select_mapping.run_git(
        repo_root, "ls-tree", "-r", "-z", "--name-only", merge_base, "--", rel_dir + "/"
    )
    _require(listed.returncode == 0)
    for path in filter(None, listed.stdout.split("\0")):
        inner = path[len(rel_dir) + 1 :]
        if GRADER_SOURCE_RE.fullmatch(inner) or SAMPLE_RE.fullmatch(inner):
            text = select_mapping.git_show(repo_root, merge_base, path)
            if text is None:
                raise UnprovenError
            target = out / inner
            target.parent.mkdir(exist_ok=True)
            target.write_text(text, encoding="utf-8")


def _read_case(case_dir: Path) -> tuple[str, dict[str, Any], dict[str, Any]]:
    yaml_path = case_dir / "case.yaml"
    data: Any = (
        validate_cases.read_case_yaml(yaml_path) if yaml_path.is_file() else None
    )
    findings: list[Any] = []
    listed = validate_cases.collect_graders(str(case_dir), "", data, findings)
    samples = validate_cases.load_samples(str(case_dir), "", findings)
    graders = {name: options for name, options, _ in listed}
    _require(not findings and len(graders) == len(listed))
    rest = data and {key: value for key, value in data.items() if key != "graders"}
    return (
        _canonical(rest),
        graders,
        {name: found for name, (_, found) in samples.items()},
    )


def _names_tested(plugin: str, options: dict[str, Any]) -> set[Any]:
    refs = case_skills.references("", "", (), (("", options, ""),))
    return {(case_skills.resolve(ref, plugin), ref.kind, ref.prefix) for ref in refs}


def _require_only_verdict_fields(
    plugin: str, old: dict[str, Any], new: dict[str, Any]
) -> None:
    fields = VERDICT_FIELDS.get(new["type"])
    if fields is None:
        raise UnprovenError
    fixed = [
        _canonical({key: value for key, value in options.items() if key not in fields})
        for options in (old, new)
    ]
    _require(fixed[0] == fixed[1])
    target = new.get("target", "last_message")
    _require(target == "last_message" or isinstance(target, dict))
    if new.get("tool") in case_skills.TOOL_KINDS:
        tested = _names_tested(plugin, new)
        _require(tested and tested == _names_tested(plugin, old))


def _keeps_answers(old: dict[str, Any], new: dict[str, Any]) -> bool:
    return all(
        {_canonical(item["answer"]) for item in old.get(key, ())}
        <= {_canonical(item["answer"]) for item in new.get(key, ())}
        for key in validate_cases.SAMPLE_KEYS
    )


def _misjudges(options: dict[str, Any], data: dict[str, Any]) -> bool:
    kind = options["type"]
    entries = [
        (key == "pass", item["answer"])
        for key in validate_cases.SAMPLE_KEYS
        for item in data.get(key, ())
    ]
    if kind == "regex" or options.get("input_match"):
        jobs = validate_cases.js_jobs("", [("", options, "")], {"": ("", data)})
        results, _ = validate_cases.run_js_jobs(jobs, CLAUDE_CODE_ENGINE)
        _require(results and "answers" in results[0])
        verdicts = [
            validate_cases.js_passed(jobs[0], seen) for seen in results[0]["answers"]
        ]
    else:
        grade = validate_cases.GRADE[kind]
        verdicts = [grade(options, answer)[0] for _, answer in entries]
    return verdicts != [must_pass for must_pass, _ in entries]


def _require_proof(
    old: dict[str, Any], new: dict[str, Any], data: dict[str, Any]
) -> None:
    findings: list[Any] = []
    validate_cases.check_grader("", "", old, findings)
    validate_cases.check_grader("", "", new, findings)
    validate_cases.check_grader_syntax("", "", "", new, findings)
    validate_cases.run_samples("", "", new, data, findings)
    jobs = validate_cases.js_jobs("", [("", new, "")], {"": ("", data)})
    validate_cases.check_js_engine(jobs, findings)
    _require(not findings and _misjudges(old, data) and not _misjudges(new, data))


def _prove(
    repo_root: str, merge_base: str, eval_abs: str, case: Any, suite_cases: list[Any]
) -> None:
    files = _changed_case_files(repo_root, merge_base, case, suite_cases)
    case_dir = Path(case.abs_dir)
    _require(
        all(
            eval_visibility.case_file_hidden(eval_abs, str(case_dir / inner), case)
            for inner in files
        )
    )
    with tempfile.TemporaryDirectory() as temp:
        _write_base_case(repo_root, merge_base, case.rel_dir, Path(temp))
        old_rest, old, old_samples = _read_case(Path(temp))
    new_rest, new, samples = _read_case(case_dir)
    _require(old_rest == new_rest and old.keys() == new.keys())
    changed = {name for name in new if _canonical(old[name]) != _canonical(new[name])}
    grader_files = {Path(inner).stem for inner in files if inner.startswith("graders/")}
    _require(changed and grader_files <= changed <= samples.keys())
    for name in changed:
        _require_only_verdict_fields(case.plugin, old[name], new[name])
        _require(_keeps_answers(old_samples.get(name, {}), samples[name]))
        _require_proof(old[name], new[name], samples[name])


def proven_by_samples(
    repo_root: str, merge_base: str, eval_abs: str, case: Any, suite_cases: list[Any]
) -> bool:
    try:
        _prove(repo_root, merge_base, eval_abs, case, suite_cases)
    except (
        UnprovenError,
        validate_cases.ParseError,
        validate_cases.UnmirroredError,
        KeyError,
        OSError,
        TypeError,
        ValueError,
    ):
        return False
    return True
