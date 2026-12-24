#!/usr/bin/env python3
"""audit-suite - static health audit for a `claude plugin eval` suite.

    audit-suite <plugin-dir|suite-dir> [--json]
    audit-suite <plugin-dir|suite-dir>... --counter NAME [--size-guide N]

Reports coverage and calibration gaps without calling a model or editing files:
  - skills with no case
  - skills with no deterministic triggering case
  - skills whose only triggering grader accepts several skills
  - judged (llm or baseline) graders without labeled samples/<grader>.json,
    and PASS/FAIL label counts for judged graders that have samples
  - legacy-only skills (only skills/<skill>/evals/evals.json)
  - skills with no should-not-fire case (advisory)

--counter prints the <field>=<number> lines a counter ceiling reads, counting a
suite once when several targets name it:
  uncalibrated_judged  judged graders without labeled samples, summed
  legacy_sets          skills that still ship a legacy evals.json, summed
  cases_over_guide     one "<plugin>:<skill> cases_over_guide=<n>" line per
                       skill with more than --size-guide cases, n the excess;
                       an empty line when no skill is over

Exit codes:
    0  target read and audited
    2  usage error, or target missing or unreadable
"""

from __future__ import annotations

import argparse
import importlib.util
import json
import re
import sys
from pathlib import Path
from typing import Any

MIN_PYTHON = (3, 10)

HERE = Path(__file__).resolve().parent
CASE_SKILLS_PY = str(HERE.parent.parent.parent / "scripts" / "case_skills.py")
VALIDATE_CASES_PY = str(
    HERE.parent.parent / "validate" / "scripts" / "validate-cases.py"
)

EVAL_DIR_NAME = re.compile(r"^[A-Za-z0-9][A-Za-z0-9._-]*$")
ROUTE_DESIGN = "/evals:design"
ROUTE_CALIBRATE = "/evals:plugin-eval"


COUNTERS = ("uncalibrated_judged", "legacy_sets", "cases_over_guide")


def _load_module(name, path):
    spec = importlib.util.spec_from_file_location(name, path)
    module = importlib.util.module_from_spec(spec)
    sys.modules[spec.name] = module
    spec.loader.exec_module(module)
    return module


case_skills = _load_module("evals_case_skills", CASE_SKILLS_PY)
validate_cases = _load_module("evals_validate_cases", VALIDATE_CASES_PY)


def _read_manifest(plugin_dir):
    for parts in ((".claude-plugin", "plugin.json"), ("plugin.json",)):
        path = Path(plugin_dir).joinpath(*parts)
        if not path.is_file():
            continue
        try:
            data = json.loads(validate_cases.read_text(str(path)))
        except (OSError, ValueError):
            return {}
        return data if isinstance(data, dict) else {}
    return None


def _plugin_manifest(path: str) -> dict[str, Any] | None:
    """The manifest of the plugin at path ({} when it has only skills/), or None."""
    manifest = _read_manifest(path)
    if manifest is None and (Path(path) / "skills").is_dir():
        return {}
    return manifest


def _plugin_name(manifest: dict[str, Any], plugin_dir: str) -> str:
    name = manifest.get("name")
    return name if isinstance(name, str) and name else Path(plugin_dir).name


def _eval_dir_name(manifest):
    experimental = manifest.get("experimental") if isinstance(manifest, dict) else None
    named = experimental.get("evals") if isinstance(experimental, dict) else None
    if isinstance(named, str) and EVAL_DIR_NAME.match(named):
        return named
    return "evals"


def resolve_target(target):
    """Resolve a plugin or suite directory to (plugin_name, plugin_dir, eval_dir)."""
    target_path = Path(target).resolve()
    target = str(target_path)
    manifest = _plugin_manifest(target)
    if manifest is not None:
        eval_dir = target_path / _eval_dir_name(manifest)
        return (
            _plugin_name(manifest, target),
            target,
            str(eval_dir) if eval_dir.is_dir() else None,
        )

    root = validate_cases.containment_root(target)
    if root and root != target:
        manifest = _plugin_manifest(root)
        if manifest is not None:
            return _plugin_name(manifest, root), root, target

    return target_path.name, None, target


def discover_skills(plugin_dir):
    """Sorted skill directory names under plugin_dir/skills/ containing SKILL.md."""
    if not plugin_dir:
        return []
    skills_dir = Path(plugin_dir) / "skills"
    if not skills_dir.is_dir():
        return []
    return sorted(
        entry.name for entry in skills_dir.iterdir() if (entry / "SKILL.md").is_file()
    )


def _read_case_yaml(
    yaml_path: Path,
) -> tuple[Any, tuple[list[Any], str] | None, str]:
    if not yaml_path.is_file():
        return None, None, ""
    try:
        yaml_data: Any = validate_cases.read_case_yaml(str(yaml_path))
    except (validate_cases.ParseError, OSError):
        return None, None, ""
    if not isinstance(yaml_data, dict):
        return yaml_data, None, ""
    tags: Any = yaml_data.get("tags")
    tag_source: tuple[list[Any], str] | None = (
        (tags, "case.yaml") if isinstance(tags, list) else None
    )
    execution: Any = yaml_data.get("execution")
    prompt = (
        execution["prompt"].strip()
        if isinstance(execution, dict) and isinstance(execution.get("prompt"), str)
        else ""
    )
    return yaml_data, tag_source, prompt


def _read_prompt_md(
    prompt_path: Path,
) -> tuple[str, tuple[list[Any], str] | None]:
    if not prompt_path.is_file():
        return "", None
    try:
        block, body = validate_cases.split_markdown(
            validate_cases.read_text(str(prompt_path))
        )
        prompt: str = body.strip()
    except (validate_cases.ParseError, OSError):
        return "", None
    if block is None:
        return prompt, None
    try:
        prompt_fm: Any = validate_cases.parse_yaml(block)
    except validate_cases.ParseError:
        return prompt, None
    if isinstance(prompt_fm, dict) and isinstance(prompt_fm.get("tags"), list):
        return prompt, (prompt_fm["tags"], "prompt.md")
    return prompt, None


def read_case(
    case_dir: str, case_rel: str
) -> tuple[str, str, list[tuple[list[Any], str]], Any]:
    """Read a case's prompt, prompt_file, tag_sources, and graders via validate-cases."""
    case_path = Path(case_dir)
    yaml_path = case_path / "case.yaml"
    prompt_path = case_path / "prompt.md"

    yaml_data, yaml_tags, prompt = _read_case_yaml(yaml_path)
    md_prompt, md_tags = _read_prompt_md(prompt_path)
    prompt = md_prompt or prompt
    tag_sources = [src for src in (yaml_tags, md_tags) if src is not None]

    prompt_file = "prompt.md" if prompt_path.is_file() else "case.yaml"
    graders = validate_cases.collect_graders(case_dir, case_rel, yaml_data, [])
    return prompt, prompt_file, tag_sources, graders


def _is_whole(value):
    return isinstance(value, int) and not isinstance(value, bool)


def _is_skill_grader(options: Any) -> bool:
    return (
        isinstance(options, dict)
        and options.get("type") == "tool_used"
        and options.get("tool") == "Skill"
    )


def _is_positive_skill_grader(options):
    if not _is_skill_grader(options):
        return False
    low = options.get("min")
    low = 1 if low is None else low
    high = options.get("max")
    if not _is_whole(low) or low < 1:
        return False
    return high is None or (_is_whole(high) and high >= low)


def _is_negated_skill_grader(options):
    return _is_skill_grader(options) and all(
        _is_whole(options.get(bound)) and options[bound] == 0
        for bound in ("min", "max")
    )


def _accepts_skill(options: Any, plugin: str, skill: str) -> bool:
    """True when a Skill call naming plugin:skill or bare skill matches the grader."""
    return any(
        validate_cases.call_matches(
            {"tool": "Skill", "input": {"skill": name}}, options
        )
        for name in (f"{plugin}:{skill}", skill)
    )


def _grader_targets_skill(grader, plugin, skill, prompt_file, *, negated=False):
    direct = case_skills.skills_under_test("", prompt_file, (), [grader], plugin)
    if (plugin, skill) in direct:
        return True
    if direct:
        return False
    _, options, _ = grader
    try:
        if not negated and _accepts_skill(options, plugin, "zz-unrelated-skill"):
            return False
        return _accepts_skill(options, plugin, skill)
    except validate_cases.Unmirrored:
        return False


def _skills_grader_accepts(grader, plugin, skills, prompt_file):
    accepted = case_skills.skills_under_test("", prompt_file, (), [grader], plugin)
    _, options, _ = grader
    try:
        probed = {
            (plugin, skill)
            for skill in skills
            if _accepts_skill(options, plugin, skill)
        }
    except validate_cases.Unmirrored:
        probed = set()
    return accepted | probed


def _read_sample_counts(case_dir, grader_name):
    rel = f"{validate_cases.SAMPLES_DIR}/{grader_name}.json"
    path = Path(case_dir) / validate_cases.SAMPLES_DIR / (grader_name + ".json")
    if not path.is_file():
        return None, f"no {rel}"
    try:
        data = json.loads(validate_cases.read_text(str(path)))
    except (OSError, ValueError):
        return None, f"{rel} not readable"
    if not isinstance(data, dict):
        return None, f"{rel} not readable"
    pass_items = data.get("pass")
    fail_items = data.get("fail")
    pass_count = len(pass_items) if isinstance(pass_items, list) else 0
    fail_count = len(fail_items) if isinstance(fail_items, list) else 0
    if pass_count + fail_count == 0:
        return None, f"{rel} has no labeled samples"
    return (pass_count, fail_count), None


def _record_skill_triggers(
    ref_skill: str,
    graders: Any,
    plugin: str,
    skills: list[str],
    prompt_file: str,
) -> tuple[bool, bool, bool]:
    has_det = False
    has_multi = False
    has_snf = False
    for grader in graders:
        _, options, _ = grader
        if _is_positive_skill_grader(options) and _grader_targets_skill(
            grader, plugin, ref_skill, prompt_file
        ):
            accepted = _skills_grader_accepts(grader, plugin, skills, prompt_file)
            if accepted == {(plugin, ref_skill)}:
                has_det = True
            else:
                has_multi = True
        if _is_negated_skill_grader(options) and _grader_targets_skill(
            grader, plugin, ref_skill, prompt_file, negated=True
        ):
            has_snf = True
    return has_det, has_multi, has_snf


def _record_judged_graders(
    case_dir: str,
    case_rel: str,
    graders: Any,
    judged_without_samples: list[dict[str, Any]],
    judged_with_samples: list[dict[str, Any]],
) -> None:
    for grader_name, options, _ in graders:
        if not isinstance(options, dict):
            continue
        kind = options.get("type")
        if kind not in validate_cases.JUDGE_TYPES:
            continue
        counts, reason = _read_sample_counts(case_dir, grader_name)
        if counts is None:
            judged_without_samples.append(
                {
                    "case": case_rel,
                    "grader": grader_name,
                    "type": kind,
                    "reason": reason,
                    "route": ROUTE_CALIBRATE,
                }
            )
        else:
            judged_with_samples.append(
                {
                    "case": case_rel,
                    "grader": grader_name,
                    "type": kind,
                    "pass": counts[0],
                    "fail": counts[1],
                }
            )


def _discover_legacy_skills(plugin_dir: str | None, skills: list[str]) -> set[str]:
    if not plugin_dir:
        return set()
    return {
        skill
        for skill in skills
        if (Path(plugin_dir) / "skills" / skill / "evals" / "evals.json").is_file()
    }


def audit(target: str) -> dict[str, Any]:
    """Audit a plugin or suite directory and return the structured report dict."""
    plugin, plugin_dir, eval_dir = resolve_target(target)
    skills = discover_skills(plugin_dir)
    skill_set = set(skills)

    has_case: set[str] = set()
    has_det_trigger: set[str] = set()
    has_multi_skill_trigger: set[str] = set()
    has_should_not_fire: set[str] = set()
    judged_without_samples: list[dict[str, Any]] = []
    judged_with_samples: list[dict[str, Any]] = []
    cases_per_skill: dict[str, int] = {}

    eval_root, case_dirs = (
        (Path(eval_dir), validate_cases.discover_cases(eval_dir))
        if eval_dir
        else (Path(), [])
    )
    for case_dir in case_dirs:
        case_rel = Path(case_dir).relative_to(eval_root).as_posix()
        prompt, prompt_file, tag_sources, graders = read_case(case_dir, case_rel)
        named = case_skills.skills_under_test(
            prompt, prompt_file, tag_sources, graders, plugin
        )

        matching_skills = sorted(
            {str(s) for p, s in named if p == plugin and s in skill_set}
        )
        for ref_skill in matching_skills:
            cases_per_skill[ref_skill] = cases_per_skill.get(ref_skill, 0) + 1
            has_case.add(ref_skill)
            has_det, has_multi, has_snf = _record_skill_triggers(
                ref_skill, graders, plugin, skills, prompt_file
            )
            if has_det:
                has_det_trigger.add(ref_skill)
            if has_multi:
                has_multi_skill_trigger.add(ref_skill)
            if has_snf:
                has_should_not_fire.add(ref_skill)

        _record_judged_graders(
            case_dir, case_rel, graders, judged_without_samples, judged_with_samples
        )

    legacy_skills = _discover_legacy_skills(plugin_dir, skills)

    no_case = [
        {"skill": f"{plugin}:{skill}", "route": ROUTE_DESIGN}
        for skill in skills
        if skill not in has_case and skill not in legacy_skills
    ]
    legacy_only = [
        {
            "skill": f"{plugin}:{skill}",
            "path": f"skills/{skill}/evals/evals.json",
            "route": ROUTE_DESIGN,
        }
        for skill in skills
        if skill not in has_case and skill in legacy_skills
    ]
    no_deterministic_trigger = [
        {"skill": f"{plugin}:{skill}", "route": ROUTE_DESIGN}
        for skill in skills
        if skill in has_case
        and skill not in has_det_trigger
        and skill not in has_multi_skill_trigger
    ]
    multi_skill_trigger_only = [
        {"skill": f"{plugin}:{skill}", "route": ROUTE_DESIGN}
        for skill in skills
        if skill in has_multi_skill_trigger and skill not in has_det_trigger
    ]
    no_should_not_fire = [
        {"skill": f"{plugin}:{skill}", "advisory": True, "route": ROUTE_DESIGN}
        for skill in skills
        if skill in has_case and skill not in has_should_not_fire
    ]

    judged_without_samples.sort(key=lambda item: (item["case"], item["grader"]))
    judged_with_samples.sort(key=lambda item: (item["case"], item["grader"]))

    return {
        "plugin": plugin,
        "plugin_dir": plugin_dir,
        "eval_dir": eval_dir,
        "skills": skills,
        "case_count": len(case_dirs),
        "counts": {
            "no_case": len(no_case),
            "no_deterministic_trigger": len(no_deterministic_trigger),
            "multi_skill_trigger_only": len(multi_skill_trigger_only),
            "judged_without_samples": len(judged_without_samples),
            "judged_with_samples": len(judged_with_samples),
            "legacy_only": len(legacy_only),
            "no_should_not_fire": len(no_should_not_fire),
            "legacy_sets": len(legacy_skills),
        },
        "cases_per_skill": dict(sorted(cases_per_skill.items())),
        "no_case": no_case,
        "no_deterministic_trigger": no_deterministic_trigger,
        "multi_skill_trigger_only": multi_skill_trigger_only,
        "judged_without_samples": judged_without_samples,
        "judged_with_samples": judged_with_samples,
        "legacy_only": legacy_only,
        "no_should_not_fire": no_should_not_fire,
    }


def _skill_rows(items: list[dict[str, Any]]) -> list[str]:
    return ["  {} [{}]".format(item["skill"], item["route"]) for item in items]


def format_text(report):
    """Format an audit report dict as human-readable lines."""
    lines = []

    lines.append(f"skills with no case: {report['counts']['no_case']}")
    lines.extend(_skill_rows(report["no_case"]))

    lines.append(
        f"skills with no deterministic triggering case: {report['counts']['no_deterministic_trigger']}"
    )
    lines.extend(_skill_rows(report["no_deterministic_trigger"]))

    lines.append(
        f"skills covered only by a multi-skill grader: {report['counts']['multi_skill_trigger_only']}"
    )
    lines.extend(_skill_rows(report["multi_skill_trigger_only"]))

    lines.append(
        f"judged graders without samples: {report['counts']['judged_without_samples']}"
    )
    lines.extend(
        "  {}/{} ({}): {} [{}]".format(
            item["case"],
            item["grader"],
            item["type"],
            item["reason"],
            item["route"],
        )
        for item in report["judged_without_samples"]
    )

    lines.append(
        f"judged graders with samples: {report['counts']['judged_with_samples']}"
    )
    lines.extend(
        f"  {item['case']}/{item['grader']} ({item['type']}): {item['pass']} PASS, {item['fail']} FAIL"
        for item in report["judged_with_samples"]
    )

    lines.append(f"legacy-only skills: {report['counts']['legacy_only']}")
    lines.extend(
        "  {} ({}) [{}]".format(item["skill"], item["path"], item["route"])
        for item in report["legacy_only"]
    )

    lines.append(
        f"skills with no should-not-fire case (advisory): {report['counts']['no_should_not_fire']}"
    )
    lines.extend(_skill_rows(report["no_should_not_fire"]))

    return "\n".join(lines)


def format_counter(
    name: str, reports: list[dict[str, Any]], size_guide: int = 0
) -> str:
    """Format one counter over several audit reports as <field>=<number> lines."""
    if name == "uncalibrated_judged":
        total = sum(r["counts"]["judged_without_samples"] for r in reports)
        return f"uncalibrated_judged={total}"
    lines: list[str] = []
    for report in reports:
        for skill, count in report["cases_per_skill"].items():
            if count > size_guide:
                lines.append(
                    f"{report['plugin']}:{skill} cases_over_guide={count - size_guide}"
                )
    return "\n".join(sorted(lines))


def count_legacy_sets(targets: list[str]) -> int:
    plugin_dirs = [resolve_target(target)[1] for target in unique_suites(targets)]
    return sum(
        len(_discover_legacy_skills(plugin_dir, discover_skills(plugin_dir)))
        for plugin_dir in plugin_dirs
    )


def unique_suites(targets: list[str]) -> list[str]:
    """Keep the first target naming each (plugin_dir, eval_dir) pair."""
    seen: dict[tuple[Any, Any], str] = {}
    for target in targets:
        seen.setdefault(resolve_target(target)[1:], target)
    return list(seen.values())


def reject_flag_combinations(
    parser: argparse.ArgumentParser, args: argparse.Namespace
) -> None:
    if len(args.target) > 1 and not args.counter:
        parser.error("several targets need --counter")
    if args.counter == "cases_over_guide" and (
        args.size_guide is None or args.size_guide < 0
    ):
        parser.error("--counter cases_over_guide needs --size-guide N (N >= 0)")
    if args.counter and args.json:
        parser.error("--json and --counter print different shapes; pass one")
    if args.size_guide is not None and args.counter != "cases_over_guide":
        parser.error("--size-guide applies only to --counter cases_over_guide")


def main(argv=None):
    """CLI entry point for audit-suite."""
    if sys.version_info < MIN_PYTHON:
        sys.stderr.write(
            f"error: audit-suite needs Python {MIN_PYTHON[0]}.{MIN_PYTHON[1]} or newer\n"
        )
        return 2
    parser = argparse.ArgumentParser(
        prog="audit-suite",
        description=__doc__,
        formatter_class=argparse.RawDescriptionHelpFormatter,
    )
    parser.add_argument(
        "target", nargs="+", help="plugin directory or eval suite directory"
    )
    parser.add_argument(
        "--json", action="store_true", help="print the audit report as JSON"
    )
    parser.add_argument(
        "--counter",
        choices=COUNTERS,
        help="print one count summed over every target, for a counter ceiling",
    )
    parser.add_argument(
        "--size-guide",
        type=int,
        help="cases per skill above which cases_over_guide counts the excess",
    )
    args = parser.parse_args(argv)
    reject_flag_combinations(parser, args)

    targets: list[str] = []
    for raw in args.target:
        target_path = Path(raw).resolve()
        if not target_path.is_dir():
            sys.stderr.write(f"error: not a directory: {raw}\n")
            return 2
        target = str(target_path)
        try:
            next(target_path.iterdir(), None)
        except OSError as error:
            sys.stderr.write(f"error: cannot read {raw} ({error})\n")
            return 2
        targets.append(target)

    if args.counter == "legacy_sets":
        print(f"legacy_sets={count_legacy_sets(targets)}")
        return 0
    if args.counter:
        print(
            format_counter(
                args.counter,
                [audit(t) for t in unique_suites(targets)],
                args.size_guide,
            )
        )
        return 0

    report = audit(targets[0])
    if args.json:
        print(json.dumps(report, indent=2))
    else:
        print(format_text(report))
    return 0


if __name__ == "__main__":
    sys.exit(main())
