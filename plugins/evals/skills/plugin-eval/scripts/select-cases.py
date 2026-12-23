#!/usr/bin/env python3
"""select-cases - select affected eval cases for a git diff.

    select-cases.py <diff-base> [--json] [--repo <dir>] [--no-compare-refusals]

Reads `git diff --name-status -M -z <diff-base>...HEAD --`, classifies each
changed file against the eval run policy, maps files to skills and cases
through the shared `case_skills.py` rule, and prints one block per affected
plugin (or `no affected cases`). When the repository has
`.github/scripts/plugin-eval/select-plugins.mjs`, each block also names the
changed paths that script refuses, which a compare run will not take.
`--no-compare-refusals` skips that script, so no file of the repository read
runs; the blocks then name no refused paths.

Exit codes:

    0  success
    2  usage error, uncommitted changes under plugins/, or unreadable git state

Python 3.8+, standard library only.
"""

from __future__ import annotations

import argparse
import collections
import importlib.util
import json
import re
import shutil
import subprocess
import sys
from pathlib import Path
from typing import Any, cast

MIN_PYTHON = (3, 8)
DEFAULT_RUNS = 3
ARMS = 2

EVAL_DIR_NAME = re.compile(r"^[A-Za-z0-9][A-Za-z0-9._-]*$")
PAID_RE = re.compile(r"""\btype["']?\s*:\s*["']?(?:llm|baseline)\b""", re.IGNORECASE)
GRADERS_HEADER_RE = re.compile(r"^graders[ \t]*:[ \t]*(?:#.*)?\r?$")

TRIGGER_TAGS = frozenset(["triggering", "no-trigger", "no-fire"])
PLUGIN_SCRIPT_DIRS = frozenset(["scripts", "lib", "tests"])
PLUGIN_DOC_FILES = frozenset(["README.md", "CHANGELOG.md"])

HERE = Path(__file__).resolve().parent
CASE_SKILLS_PY = str(HERE.parents[2] / "scripts" / "case_skills.py")
CASE_COVERS_PY = str(Path(CASE_SKILLS_PY).with_name("case_covers.py"))
VALIDATE_CASES_PY = str(HERE.parents[1] / "validate" / "scripts" / "validate-cases.py")
SELECT_MAPPING_PY = str(HERE / "select_mapping.py")
SELECT_CLASSIFIER_PY = str(HERE / "select_classifier.py")
EVAL_VISIBILITY_PY = str(HERE / "eval_visibility.py")
SELECT_PLUGINS_MJS = (".github", "scripts", "plugin-eval", "select-plugins.mjs")
COMPARE_ARMS_SH = (".github", "scripts", "plugin-eval", "compare-arms.sh")
SELECT_PLUGINS_HEADER = "a selected plugin changes more than"
REFUSED_PLUGIN_RE = re.compile(r'^"?plugins/([^/:"\\]+)[/:]')
COMPARE_DIRS = frozenset(["skills", "agents", "context", "evals"])
SUITE_ONLY_REASON = (
    "no file of this plugin under skills/, agents/, context/ or evals/ changed,"
    " so a compare run refuses it; run these in a suite run on the default branch after merge"
)
COMPARE_REFUSED_ADVICE = (
    "a compare run refuses these, so run the cases in a suite run"
    " on the default branch after merge"
)
NO_RUN_EXEMPT_REASON = (
    "the description or when_to_use edit changes only routing clauses, skill tokens,"
    " glossary-decided terms, letter case or emphasis, so it runs no case"
)
ADDED_TEXT_ADVICE = (
    "text added here runs no case; link the observed failure behind each new"
    " instruction rule in the pull request, or add a case that fails without it"
)


def _load_module(name, path):
    if name in sys.modules:
        return sys.modules[name]
    spec = importlib.util.spec_from_file_location(name, path)
    module = importlib.util.module_from_spec(spec)
    sys.modules[spec.name] = module
    spec.loader.exec_module(module)
    return module


case_skills = _load_module("evals_case_skills", CASE_SKILLS_PY)
case_covers: Any = _load_module("evals_case_covers", CASE_COVERS_PY)
validate_cases = _load_module("evals_validate_cases", VALIDATE_CASES_PY)
select_mapping = _load_module("evals_select_mapping", SELECT_MAPPING_PY)
select_classifier = _load_module("evals_select_classifier", SELECT_CLASSIFIER_PY)
eval_visibility = _load_module("evals_eval_visibility", EVAL_VISIBILITY_PY)

NO_SIBLINGS: frozenset[str] = frozenset()

CaseInfo = collections.namedtuple(
    "CaseInfo",
    (
        "plugin",
        "name",
        "rel_dir",
        "abs_dir",
        "runs",
        "judged_only",
        "skills",
        "skill_prefixes",
        "agents",
        "agent_prefixes",
        "is_trigger_or_no_fire",
        "unread_graders",
        "prompt",
        "covers",
        "siblings",
    ),
    defaults=(None, NO_SIBLINGS),
)


def eval_dir_of(plugin_dir):
    """Return the eval directory name declared by plugin.json, else `evals`."""
    plugin_root = Path(plugin_dir)
    for parts in ((".claude-plugin", "plugin.json"), ("plugin.json",)):
        manifest_path = plugin_root.joinpath(*parts)
        if not manifest_path.is_file():
            continue
        try:
            with Path(manifest_path).open("r", encoding="utf-8") as handle:
                manifest = json.load(handle)
        except (OSError, ValueError):
            continue
        experimental = (
            manifest.get("experimental") if isinstance(manifest, dict) else None
        )
        named = experimental.get("evals") if isinstance(experimental, dict) else None
        if isinstance(named, str) and EVAL_DIR_NAME.match(named):
            return named
    return "evals"


def _effective_runs(yaml_data, prompt_fm):
    for source in (prompt_fm, yaml_data):
        if isinstance(source, dict) and "runs" in source:
            val = source["runs"]
            if isinstance(val, int) and not isinstance(val, bool) and val > 0:
                return val
    return DEFAULT_RUNS


def _is_yaml_body_line(line: str) -> bool:
    stripped = line.strip()
    return stripped != "" and not stripped.startswith("#")


def _indent_of(line: str) -> int:
    return len(line) - len(line.lstrip())


def _grader_items(lines):
    header = next(
        (idx for idx, line in enumerate(lines) if GRADERS_HEADER_RE.match(line)), -1
    )
    if header == -1:
        return None
    first = next(
        (
            idx
            for idx in range(header + 1, len(lines))
            if _is_yaml_body_line(lines[idx])
        ),
        -1,
    )
    if first == -1 or not lines[first].lstrip().startswith("-"):
        return None
    dash = _indent_of(lines[first])
    items: list[list[int]] = []
    for idx in range(first, len(lines)):
        line = lines[idx]
        if not _is_yaml_body_line(line):
            continue
        ind = _indent_of(line)
        if ind < dash or (ind == dash and not line[dash:].startswith("-")):
            break
        if ind == dash:
            items.append([idx, idx + 1])
        else:
            items[-1][1] = idx + 1
    return header, items


def _strip_case_yaml(text):
    lines = text.split("\n")
    shape = _grader_items(lines)
    if shape is not None:
        header, items = shape
        paid = [
            bool(PAID_RE.search("\n".join(lines[start:end]))) for start, end in items
        ]
    else:
        header, items, paid = -1, [], []

    if not any(paid):
        if PAID_RE.search(text):
            raise ValueError("a paid grader outside a block graders list")
        return len(items) if shape is not None else None

    if all(paid):
        cuts = [(header, items[-1][1])]
    else:
        cuts = [item for item, is_paid in zip(items, paid) if is_paid]  # noqa: B905  # Python 3.8 minimum

    stripped = "\n".join(
        line
        for idx, line in enumerate(lines)
        if not any(start <= idx < end for start, end in cuts)
    )
    if PAID_RE.search(stripped):
        raise ValueError("a paid line is left after the cut")

    before = validate_cases.parse_yaml(text)
    after = validate_cases.parse_yaml(stripped)
    graders = before.get("graders") if isinstance(before, dict) else None
    if not isinstance(graders, list) or len(graders) != len(items):
        raise ValueError("the graders list does not match its lines")

    expected = dict(before)
    remaining_graders = [
        g
        for g, is_paid in zip(graders, paid)  # noqa: B905  # Python 3.8 minimum
        if not is_paid
    ]
    if remaining_graders:
        expected["graders"] = remaining_graders
    else:
        expected.pop("graders", None)
    if after != expected:
        raise ValueError("the cut changed more than the paid graders")

    for grader, is_paid in zip(graders, paid):  # noqa: B905  # Python 3.8 minimum
        if not is_paid:
            continue
        gname = grader.get("name") if isinstance(grader, dict) else None
        name_text = "undefined" if gname is None else str(gname)
        if not EVAL_DIR_NAME.match(name_text):
            raise ValueError("paid grader name is not a plain file name")

    return len(remaining_graders)


def _case_is_judged_only(case_dir):
    case_path = Path(case_dir)
    grader_dir = case_path / "graders"
    md_files = (
        sorted(p.name for p in grader_dir.iterdir() if p.name.endswith(".md"))
        if grader_dir.is_dir()
        else []
    )
    paid_files = []
    for filename in md_files:
        try:
            text = validate_cases.read_text(str(grader_dir / filename))
        except OSError:
            continue
        if PAID_RE.search(text):
            paid_files.append(filename)

    yaml_path = case_path / "case.yaml"
    original = None
    if yaml_path.is_file():
        try:
            original = validate_cases.read_text(str(yaml_path))
        except OSError:
            original = None

    if not paid_files and (original is None or not PAID_RE.search(original)):
        return False

    try:
        if original is None:
            yaml_left = 0
        else:
            yaml_left = _strip_case_yaml(original)
            if yaml_left is None:
                parsed = validate_cases.parse_yaml(original)
                graders = parsed.get("graders") if isinstance(parsed, dict) else None
                yaml_left = len(graders) if isinstance(graders, list) else 0
    except (ValueError, validate_cases.ParseError):
        return True

    return (yaml_left + len(md_files) - len(paid_files)) == 0


def _load_case_sources(
    yaml_path: Path, prompt_path: Path
) -> tuple[Any, Any, str, list[tuple[list[Any], str]], list[str]]:
    yaml_data = None
    prompt_fm = None
    prompt = ""
    tag_sources: list[tuple[list[Any], str]] = []
    all_tags: list[str] = []

    if yaml_path.is_file():
        try:
            yaml_data = select_mapping._parse_case_yaml_text(
                validate_cases.read_text(str(yaml_path))
            )
        except (OSError, validate_cases.ParseError):
            yaml_data = None
        if isinstance(yaml_data, dict):
            tags = yaml_data.get("tags")
            if isinstance(tags, list):
                tag_sources.append((tags, "case.yaml"))
                all_tags.extend(str(t) for t in tags)
            execution = yaml_data.get("execution")
            if isinstance(execution, dict) and isinstance(execution.get("prompt"), str):
                prompt = execution["prompt"].strip()

    if prompt_path.is_file():
        try:
            block, body = select_mapping._split_frontmatter_loose(
                validate_cases.read_text(str(prompt_path))
            )
            prompt = body.strip() or prompt
            if block is not None:
                prompt_fm = validate_cases.parse_yaml(block)
        except (OSError, validate_cases.ParseError):
            pass
        if isinstance(prompt_fm, dict):
            tags = prompt_fm.get("tags")
            if isinstance(tags, list):
                tag_sources.append((tags, "prompt.md"))
                all_tags.extend(str(t) for t in tags)
    return yaml_data, prompt_fm, prompt, tag_sources, all_tags


def _scan_case_graders(
    graders: list[Any], name: str, prompt_file: str
) -> tuple[bool, list[str]]:
    has_skill_grader = False
    unread_graders: list[str] = []
    for grader in graders:
        gname, options, _ = grader
        if not isinstance(options, dict) or options.get("type") != "tool_used":
            continue
        tool = options.get("tool")
        if tool == "Skill":
            has_skill_grader = True
        if tool not in case_skills.TOOL_KINDS:
            continue
        pattern = options.get("input_match")
        if (
            isinstance(pattern, str)
            and pattern.strip()
            and not case_skills.references("", prompt_file, (), (grader,))
        ):
            unread_graders.append(f"{name}/{gname}")
    return has_skill_grader, unread_graders


def load_case(repo_root, plugin, eval_dir, case_dir):
    """Load one eval case into a CaseInfo record."""
    case_path = Path(case_dir)
    rel_from_eval = case_path.relative_to(eval_dir).as_posix()
    rel_dir = case_path.relative_to(repo_root).as_posix()
    yaml_path = case_path / "case.yaml"
    prompt_path = case_path / "prompt.md"

    yaml_data, prompt_fm, prompt, tag_sources, all_tags = _load_case_sources(
        yaml_path, prompt_path
    )
    name = (
        yaml_data.get("name")
        if isinstance(yaml_data, dict)
        and isinstance(yaml_data.get("name"), str)
        and yaml_data.get("name")
        else case_path.name
    )

    siblings: frozenset[str] = frozenset(
        sibling.name
        for sibling in cast(
            "set[Path]",
            validate_cases.case_siblings(
                validate_cases.sibling_root(eval_dir), case_dir
            ),
        )
    )
    graders = validate_cases.collect_graders(case_dir, rel_from_eval, yaml_data, [])
    prompt_file = "prompt.md" if prompt_path.is_file() else "case.yaml"
    refs = case_skills.references(prompt, prompt_file, tag_sources, graders)

    skills = case_skills.skills_under_test(
        prompt, prompt_file, tag_sources, graders, plugin
    )
    for ref in refs:
        if ref.kind == "skill" and ref.plugin is None:
            skills.update(case_skills.resolve(ref, sibling) for sibling in siblings)
    skill_prefixes = {
        case_skills.resolve(ref, plugin)
        for ref in refs
        if ref.kind == "skill" and ref.prefix
    }
    agents = {case_skills.resolve(ref, plugin) for ref in refs if ref.kind == "agent"}
    agent_prefixes = {
        case_skills.resolve(ref, plugin)
        for ref in refs
        if ref.kind == "agent" and ref.prefix
    }

    has_skill_grader, unread_graders = _scan_case_graders(graders, name, prompt_file)

    try:
        entries = case_covers.read_covers(case_dir)
        covers = None if entries is None else tuple(entries)
    except (OSError, ValueError):
        covers = None

    slash_invoked = bool(validate_cases.SLASH_SKILL.match(prompt or ""))
    is_trigger_or_no_fire = (has_skill_grader and not slash_invoked) or any(
        tag.lower() in TRIGGER_TAGS for tag in all_tags
    )
    return CaseInfo(
        plugin=plugin,
        name=name,
        rel_dir=rel_dir,
        abs_dir=case_dir,
        runs=_effective_runs(yaml_data, prompt_fm),
        judged_only=_case_is_judged_only(case_dir),
        skills=frozenset(skills),
        skill_prefixes=frozenset(skill_prefixes),
        agents=frozenset(agents),
        agent_prefixes=frozenset(agent_prefixes),
        is_trigger_or_no_fire=is_trigger_or_no_fire,
        unread_graders=tuple(unread_graders),
        prompt=prompt,
        covers=covers,
        siblings=siblings,
    )


def load_all_suites(repo_root):
    """Discover every plugin's eval directory and CaseInfo list."""
    plugins_dir = Path(repo_root) / "plugins"
    eval_dirs = {}
    cases_by_plugin = collections.defaultdict(list)
    if not plugins_dir.is_dir():
        return eval_dirs, cases_by_plugin
    for plugin_dir in sorted(plugins_dir.iterdir(), key=lambda p: p.name):
        plugin = plugin_dir.name
        if not plugin_dir.is_dir() or plugin.startswith("."):
            continue
        ed_name = eval_dir_of(str(plugin_dir))
        eval_dirs[plugin] = ed_name
        eval_abs = plugin_dir / ed_name
        if not eval_abs.is_dir():
            continue
        eval_abs_str = str(eval_abs)
        for case_dir in validate_cases.discover_cases(eval_abs_str):
            cases_by_plugin[plugin].append(
                load_case(repo_root, plugin, eval_abs_str, case_dir)
            )
    return eval_dirs, cases_by_plugin


def plugin_diff_paths(repo_root, merge_base):
    """List the plugin paths changed since merge_base as compare-arms.sh lists
    them (no renames, git's default path quoting), or None when git fails."""
    git_exe = shutil.which("git") or "git"
    diff = subprocess.run(  # noqa: S603  # trusted git executable resolved via shutil.which
        [
            git_exe,
            "-C",
            repo_root,
            "diff",
            "--no-renames",
            "--name-only",
            merge_base,
            "HEAD",
            "--",
            "plugins",
        ],
        capture_output=True,
        text=True,
        encoding="utf-8",
        errors="replace",
    )
    if diff.returncode != 0:
        return None
    return [path for path in diff.stdout.split("\n") if path]


def compare_plugins(repo_root, diff_paths):
    """Return the plugins a compare run takes: compare-arms.sh refuses a
    plugin with no changed path under its skills/, agents/, context/ or evals/.
    Returns None when the repository has no such script or git failed."""
    if diff_paths is None or not Path(repo_root).joinpath(*COMPARE_ARMS_SH).is_file():
        return None
    return {
        parts[1]
        for parts in (path.split("/") for path in diff_paths)
        if len(parts) >= 4 and parts[2] in COMPARE_DIRS
    }


def compare_refusals(repo_root, merge_base, diff_paths):
    """Map each plugin name to the `<path>: <reason>` lines compare mode refuses.

    Runs the repository's own select-plugins.mjs on diff_paths, the plugin
    paths changed since merge_base, without each plugin's tests/, which
    compare-arms.sh leaves out.
    Returns {} when the repository has no such script, None when it cannot run.
    """
    script = str(Path(repo_root).joinpath(*SELECT_PLUGINS_MJS))
    if not Path(script).is_file():
        return {}
    if diff_paths is None:
        return None
    paths = [path for path in diff_paths if path.split("/")[2:3] != ["tests"]]
    if not paths:
        return {}
    node = shutil.which("node")
    if node is None:
        return None
    done = subprocess.run(  # noqa: S603  # trusted node executable resolved via shutil.which
        [node, script, "--repo", repo_root, "--base", merge_base, "--head", "HEAD"],
        input="\n".join(paths) + "\n",
        capture_output=True,
        text=True,
        encoding="utf-8",
        errors="replace",
    )
    if done.returncode == 0:
        return {}
    lines = done.stderr.splitlines()
    if (
        done.returncode != 1
        or not lines
        or not lines[0].startswith(SELECT_PLUGINS_HEADER)
    ):
        return None
    refused = collections.defaultdict(list)
    for line in lines[1:]:
        match = REFUSED_PLUGIN_RE.match(line)
        if match:
            refused[match.group(1)].append(line)
    return refused


def select_cases(repo_root, diff_base, merge_base, refusals=True):
    """Compute affected cases per plugin for `diff_base...HEAD`."""
    entries = select_mapping.changed_entries(repo_root, diff_base)
    if entries is None:
        return None
    diff_paths = plugin_diff_paths(repo_root, merge_base)
    comparable = compare_plugins(repo_root, diff_paths)
    refused = compare_refusals(repo_root, merge_base, diff_paths) if refusals else {}
    if refused is None:
        sys.stderr.write(
            "warning: select-plugins.mjs gave no readable result; compare-mode refusals are unchecked\n"
        )
        refused = {}
    deps = select_classifier.SelectionDeps(
        load_all_suites=load_all_suites,
        select_mapping=select_mapping,
        case_covers=case_covers,
        eval_visibility=eval_visibility,
        arms=ARMS,
        plugin_script_dirs=PLUGIN_SCRIPT_DIRS,
        plugin_doc_files=PLUGIN_DOC_FILES,
    )
    ctx = select_classifier.SelectionContext(repo_root, diff_base, merge_base, deps)
    typed_entries = cast("list[tuple[str, str, str | None]]", entries)
    state = select_classifier.SelectionState(ctx, typed_entries)
    for code, rel_path in state.expand_entries(typed_entries):
        state.classify_entry(code, rel_path)
    select_mapping._pair_unmatched_agent_renames(
        repo_root,
        merge_base,
        select_mapping.AgentRenameCandidates(
            deleted=state.deleted_agents,
            added=state.added_agents,
            dispatchers=state.modified_dispatchers,
        ),
        state.changed_agents,
    )
    state.apply_skill_changes()
    state.apply_agent_changes()
    return state.build_result(comparable, refused)


def format_text(result):
    """Format the per-plugin selection dictionary as Contracts text blocks."""
    if not result:
        return "no affected cases"
    blocks = []
    list_keys = (
        "cases",
        "judged",
        "affected-no-run",
        "uncovered",
        "run-after-merge",
        "plugin-wide",
        "unmapped",
        "unread-graders",
    )
    for plugin_key in sorted(result):
        data = result[plugin_key]
        lines = ["plugin: " + plugin_key]
        for key in list_keys:
            values = data[key]
            if values:
                lines.append("{}: {}".format(key, " ".join(values)))
            if key == "affected-no-run" and data["no-run-exempt"]:
                lines.append(
                    "no-run-exempt: {}; {}".format(
                        " ".join(data["no-run-exempt"]), NO_RUN_EXEMPT_REASON
                    )
                )
        if data.get("suite-only"):
            lines.append(
                "suite-only: {}; {}".format(
                    " ".join(data["suite-only"]), SUITE_ONLY_REASON
                )
            )
        if data.get("compare-refused"):
            lines.append(
                "compare-refused: {}; {}".format(
                    "; ".join(data["compare-refused"]), COMPARE_REFUSED_ADVICE
                )
            )
        if data["added-text"]:
            lines.append(
                "added-text: {}; {}".format(
                    " ".join(data["added-text"]), ADDED_TEXT_ADVICE
                )
            )
        lines.append(f"agent-runs: {data['agent-runs']}")
        blocks.append("\n".join(lines))
    return "\n\n".join(blocks)


def main(argv=None):
    """CLI entry point for select-cases."""
    if sys.version_info < MIN_PYTHON:
        sys.stderr.write(
            f"error: select-cases needs Python {MIN_PYTHON[0]}.{MIN_PYTHON[1]} or newer\n"
        )
        return 2
    parser = argparse.ArgumentParser(
        prog="select-cases",
        description=__doc__,
        formatter_class=argparse.RawDescriptionHelpFormatter,
    )
    parser.add_argument("diff_base", help="git diff base ref or commit")
    parser.add_argument(
        "--json",
        action="store_true",
        help="print the result as a JSON object keyed by plugin",
    )
    parser.add_argument(
        "--repo",
        default=str(Path.cwd()),
        help="path to the git repository (default: current directory)",
    )
    parser.add_argument(
        "--no-compare-refusals",
        dest="refusals",
        action="store_false",
        help="run no script of the repository read, so name no compare-refused paths",
    )
    args = parser.parse_args(argv)

    repo_path = Path(args.repo).resolve()
    repo_arg = str(repo_path)
    if not repo_path.is_dir():
        sys.stderr.write(f"error: not a directory: {args.repo}\n")
        return 2
    repo_root = select_mapping.resolve_repo_root(repo_arg)
    if repo_root is None:
        sys.stderr.write(f"error: not a git repository: {args.repo}\n")
        return 2
    merge_base = select_mapping.resolve_merge_base(repo_root, args.diff_base)
    if merge_base is None:
        sys.stderr.write(f"error: unreadable diff base: {args.diff_base}\n")
        return 2
    dirty = select_mapping.has_uncommitted_plugin_changes(repo_root)
    if dirty is None:
        sys.stderr.write("error: failed to read git status\n")
        return 2
    if dirty:
        sys.stderr.write(
            "error: uncommitted changes under plugins/; select-cases reads committed state only\n"
        )
        return 2

    result = select_cases(repo_root, args.diff_base, merge_base, args.refusals)
    if result is None:
        sys.stderr.write(f"error: failed to read git diff against {args.diff_base}\n")
        return 2

    if args.json:
        print(json.dumps(result, indent=2))
    else:
        print(format_text(result))
    return 0


if __name__ == "__main__":
    sys.exit(main())
