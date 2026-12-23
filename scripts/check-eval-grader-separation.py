"""Fail when a diff edits plugin instructions and weakens evals in the same plugin."""

from __future__ import annotations

import argparse
import collections
import json
import os
import re
import shutil
import subprocess
import sys
from dataclasses import dataclass
from pathlib import Path
from typing import Any, NoReturn, cast

SCRIPT_DIR = Path(__file__).resolve().parent
if str(SCRIPT_DIR) not in sys.path:
    sys.path.insert(0, str(SCRIPT_DIR))

# outside-limit: python3 -I omits the script directory from sys.path
from eval_grader_weakening import (  # noqa: E402
    Weakening,
    check_evals_json_weakening,
    check_matchers_json_weakening,
    check_samples_json_weakening,
    compare_grader_dicts,
    compare_rubric_text,
    grader_body_signature,
    to_int,
)

# outside-limit: python3 -I omits the script directory from sys.path
from eval_grader_yaml import (  # noqa: E402
    ParseError,
    parse_markdown_grader,
    parse_yaml_mapping,
)

INSTRUCTION_TOP_DIRS = frozenset({"agents", "commands", "reference", "context"})
SKILL_EXCLUDED_SUBDIRS = frozenset({"evals", "tests", "fixtures"})
EVAL_DIR_NAME_RE = re.compile(r"^[A-Za-z0-9][A-Za-z0-9._-]*$")
DEFAULT_RUNS = 3


class CheckEnvError(Exception):
    """Raised when git or environment state prevents running the check."""


@dataclass(frozen=True)
class DiffEntry:
    status: str
    old_path: str
    new_path: str
    similarity: int | None = None


@dataclass(frozen=True)
class PluginFindings:
    plugin: str
    instruction_paths: tuple[str, ...]
    weakenings: tuple[Weakening, ...]


def die_env(message: str) -> NoReturn:
    print(f"check-eval-grader-separation: {message}", file=sys.stderr)
    raise SystemExit(2)


def _git_bin() -> str:
    git = shutil.which("git")
    if git is None:
        raise CheckEnvError("git is not on PATH")
    return git


def _run_git(root: Path, args: list[str], *, check: bool = True) -> bytes:
    cmd = [_git_bin(), "-C", str(root), *args]
    try:
        # false-positive: fixed git executable resolved via shutil.which with list argv
        proc = subprocess.run(  # noqa: S603
            cmd,
            capture_output=True,
            check=False,
        )
    except OSError as exc:
        raise CheckEnvError(f"failed to run git: {exc}") from exc
    if check and proc.returncode != 0:
        err = proc.stderr.decode("utf-8", errors="replace").strip()
        raise CheckEnvError(f"git {' '.join(args[:3])} failed: {err}")
    return proc.stdout


def resolve_repo_root(explicit_root: str | None) -> Path:
    if explicit_root is not None:
        candidate = Path(explicit_root)
    else:
        env_root = os.environ.get("CHECK_DATA_ROOT")
        candidate = Path(env_root) if env_root else Path.cwd()
    if not candidate.is_dir():
        raise CheckEnvError(f"repository directory does not exist: {candidate}")
    raw = _run_git(candidate, ["rev-parse", "--show-toplevel"])
    return Path(raw.decode("utf-8", errors="replace").strip())


def resolve_base_commit(root: Path, base_ref: str) -> str:
    verify = _run_git(
        root,
        ["rev-parse", "--verify", "--quiet", f"{base_ref}^{{commit}}"],
        check=False,
    )
    resolved = verify.decode("utf-8", errors="replace").strip()
    if not resolved:
        raise CheckEnvError(f"base ref '{base_ref}' does not resolve to a commit")
    mb = _run_git(root, ["merge-base", resolved, "HEAD"], check=False)
    merge_base = mb.decode("utf-8", errors="replace").strip()
    return merge_base or resolved


def load_diff_entries(
    root: Path, base_commit: str, *, working_tree: bool
) -> list[DiffEntry]:
    args = ["diff", "--name-status", "-M", "-z", base_commit]
    if not working_tree:
        args.append("HEAD")
    raw = _run_git(root, args)
    if not raw:
        return []
    tokens = [t.decode("utf-8", errors="replace") for t in raw.split(b"\0")]
    if tokens and tokens[-1] == "":
        tokens.pop()
    entries: list[DiffEntry] = []
    idx = 0
    while idx < len(tokens):
        code = tokens[idx]
        idx += 1
        kind = code[:1]
        if kind in ("R", "C"):
            if idx + 1 >= len(tokens):
                raise CheckEnvError("malformed git diff -z output for rename/copy")
            sim_str = code[1:]
            sim = int(sim_str) if sim_str.isdigit() else None
            entries.append(DiffEntry(kind, tokens[idx], tokens[idx + 1], sim))
            idx += 2
        else:
            if idx >= len(tokens):
                raise CheckEnvError("malformed git diff -z output")
            path = tokens[idx]
            idx += 1
            entries.append(DiffEntry(kind, path, path, None))
    return entries


class RepoReader:
    """Reads file blobs from the base commit and head commit (or working tree)."""

    def __init__(self, root: Path, base_commit: str, *, working_tree: bool) -> None:
        self.root = root
        self.base_commit = base_commit
        self.working_tree = working_tree
        self._base_cache: dict[str, str | None] = {}
        self._head_cache: dict[str, str | None] = {}
        self._tree_cache: dict[tuple[str, str], list[str]] = {}

    def _read_blob(self, ref: str, rel_path: str) -> str | None:
        listed = _run_git(
            self.root,
            ["ls-tree", "--name-only", ref, "--", rel_path],
            check=False,
        )
        if not listed.strip():
            return None
        raw = _run_git(self.root, ["show", f"{ref}:{rel_path}"], check=False)
        return raw.decode("utf-8", errors="replace")

    def read_base(self, rel_path: str) -> str | None:
        if rel_path not in self._base_cache:
            self._base_cache[rel_path] = self._read_blob(self.base_commit, rel_path)
        return self._base_cache[rel_path]

    def read_head(self, rel_path: str) -> str | None:
        if rel_path not in self._head_cache:
            if self.working_tree:
                disk = self.root / rel_path
                if disk.is_file():
                    try:
                        self._head_cache[rel_path] = disk.read_text(
                            encoding="utf-8", errors="replace"
                        )
                    except OSError as exc:
                        raise CheckEnvError(f"cannot read {rel_path}: {exc}") from exc
                else:
                    self._head_cache[rel_path] = None
            else:
                self._head_cache[rel_path] = self._read_blob("HEAD", rel_path)
        return self._head_cache[rel_path]

    def list_dir(self, side: str, rel_dir: str) -> list[str]:
        key = (side, rel_dir)
        if key in self._tree_cache:
            return self._tree_cache[key]
        if side == "head" and self.working_tree:
            target = self.root / rel_dir
            files = (
                sorted(
                    p.relative_to(self.root).as_posix()
                    for p in target.iterdir()
                    if p.is_file()
                )
                if target.is_dir()
                else []
            )
        else:
            ref = self.base_commit if side == "base" else "HEAD"
            raw = _run_git(
                self.root,
                ["ls-tree", "--name-only", "-r", ref, "--", rel_dir],
                check=False,
            )
            files = sorted(
                line
                for line in raw.decode("utf-8", errors="replace").splitlines()
                if line
            )
        self._tree_cache[key] = files
        return files


def plugin_of(rel_path: str) -> str | None:
    parts = rel_path.split("/")
    if len(parts) >= 3 and parts[0] == "plugins":
        return parts[1]
    return None


def resolve_eval_dir_name(reader: RepoReader, plugin: str) -> str:
    manifest_path = f"plugins/{plugin}/.claude-plugin/plugin.json"
    for content in (reader.read_head(manifest_path), reader.read_base(manifest_path)):
        if not content:
            continue
        try:
            data = json.loads(content)
        except ValueError:
            continue
        if isinstance(data, dict):
            data_map = cast(dict[str, Any], data)
            exp = data_map.get("experimental")
            if isinstance(exp, dict):
                exp_map = cast(dict[str, Any], exp)
                named = exp_map.get("evals")
                if isinstance(named, str) and EVAL_DIR_NAME_RE.match(named):
                    return named
    return "evals"


def is_instruction_path(rel_path: str) -> bool:
    parts = rel_path.split("/")
    if len(parts) < 4 or parts[0] != "plugins" or not rel_path.endswith(".md"):
        return False
    top = parts[2]
    if top == "skills":
        if len(parts) < 5:
            return False
        return parts[4] not in SKILL_EXCLUDED_SUBDIRS
    return top in INSTRUCTION_TOP_DIRS


def eval_root_of(rel_path: str, eval_dir_name: str) -> str | None:
    parts = rel_path.split("/")
    if len(parts) < 4 or parts[0] != "plugins":
        return None
    if parts[2] == eval_dir_name:
        return f"plugins/{parts[1]}/{eval_dir_name}"
    if len(parts) >= 6 and parts[2] == "skills" and parts[4] == "evals":
        return f"plugins/{parts[1]}/skills/{parts[3]}/evals"
    return None


def is_rubric_file(rel_path: str) -> bool:
    name = Path(rel_path).name.lower()
    return "rubric" in name and name.endswith((".md", ".yaml", ".yml", ".json", ".txt"))


def _load_case_graders(
    reader: RepoReader, side: str, case_dir: str
) -> tuple[dict[str, dict[str, Any]], int | None]:
    graders: dict[str, dict[str, Any]] = {}
    runs: int | None = None
    read_fn = reader.read_base if side == "base" else reader.read_head

    case_yaml_path = f"{case_dir}/case.yaml"
    case_yaml_text = read_fn(case_yaml_path)
    if case_yaml_text is not None:
        parsed = parse_yaml_mapping(case_yaml_text, case_yaml_path)
        runs = to_int(parsed.get("runs"))
        raw_graders = parsed.get("graders")
        if isinstance(raw_graders, list):
            for idx, item in enumerate(cast(list[Any], raw_graders)):
                if not isinstance(item, dict):
                    continue
                item_map = cast(dict[str, Any], item)
                name = str(item_map.get("name") or f"unnamed-{idx}")
                graders[name] = item_map

    graders_dir = f"{case_dir}/graders"
    for gpath in reader.list_dir(side, graders_dir):
        if not gpath.endswith(".md"):
            continue
        gtext = read_fn(gpath)
        if gtext is None:
            continue
        parsed_g = parse_markdown_grader(gtext, gpath)
        name = str(parsed_g.get("name") or Path(gpath).stem)
        graders[name] = parsed_g

    return graders, runs


def check_case_dir_weakening(reader: RepoReader, case_dir: str) -> list[Weakening]:
    weakenings: list[Weakening] = []
    base_graders, base_runs = _load_case_graders(reader, "base", case_dir)
    head_graders, head_runs = _load_case_graders(reader, "head", case_dir)
    case_path = f"{case_dir}/case.yaml"

    if base_runs is not None or head_runs is not None:
        eff_b = DEFAULT_RUNS if base_runs is None else base_runs
        eff_h = DEFAULT_RUNS if head_runs is None else head_runs
        if eff_h < eff_b:
            weakenings.append(
                Weakening(case_path, f"lowered case runs ({eff_b} -> {eff_h})")
            )

    removed_names = sorted(set(base_graders) - set(head_graders))
    added_sigs = {
        grader_body_signature(head_graders[n])
        for n in set(head_graders) - set(base_graders)
    }
    weakenings.extend(
        Weakening(case_path, f"removed grader '{name}'")
        for name in removed_names
        if grader_body_signature(base_graders[name]) not in added_sigs
    )

    for name in sorted(set(base_graders) & set(head_graders)):
        label = f"grader '{name}'"
        weakenings.extend(
            Weakening(case_path, reason)
            for reason in compare_grader_dicts(
                label, base_graders[name], head_graders[name]
            )
        )

    return weakenings


def _case_dir_for_eval_file(rel_path: str, eval_root: str) -> str | None:
    prefix = eval_root + "/"
    if not rel_path.startswith(prefix):
        return None
    inner = rel_path[len(prefix) :].split("/")
    if len(inner) == 2 and inner[1] in ("case.yaml", "prompt.md", "matchers.json"):
        return f"{eval_root}/{inner[0]}"
    if len(inner) == 3 and inner[1] == "graders" and inner[2].endswith(".md"):
        return f"{eval_root}/{inner[0]}"
    return None


def _deleted_artifact_reason(rel_path: str, eval_root: str) -> str | None:
    prefix = eval_root + "/"
    if not rel_path.startswith(prefix):
        return None
    inner = rel_path[len(prefix) :].split("/")
    if inner == ["evals.json"]:
        return "deleted legacy eval suite"
    if len(inner) == 2 and inner[1] == "case.yaml":
        return "deleted eval case"
    if len(inner) == 2 and inner[1] == "prompt.md":
        return "deleted eval prompt"
    if len(inner) == 2 and inner[1] == "matchers.json":
        return "deleted matcher spec"
    if len(inner) == 3 and inner[1] == "graders" and inner[2].endswith(".md"):
        return None
    if len(inner) == 3 and inner[1] == "samples" and inner[2].endswith(".json"):
        return "deleted grader samples"
    if is_rubric_file(rel_path):
        return "deleted eval rubric"
    return None


def _collect_retirements(
    entries: list[DiffEntry],
) -> tuple[set[str], set[tuple[str, str]]]:
    retired_plugins: set[str] = set()
    retired_skills: set[tuple[str, str]] = set()
    for entry in entries:
        if entry.status != "D":
            continue
        parts = entry.old_path.split("/")
        if (
            len(parts) == 4
            and parts[0] == "plugins"
            and parts[2] == ".claude-plugin"
            and parts[3] == "plugin.json"
        ):
            retired_plugins.add(parts[1])
        elif (
            len(parts) == 5
            and parts[0] == "plugins"
            and parts[2] == "skills"
            and parts[4] == "SKILL.md"
        ):
            retired_skills.add((parts[1], parts[3]))
    return retired_plugins, retired_skills


def _is_retired_skill_eval(rel_path: str, retired_skills: set[tuple[str, str]]) -> bool:
    parts = rel_path.split("/")
    return (
        len(parts) >= 6
        and parts[0] == "plugins"
        and parts[2] == "skills"
        and parts[4] == "evals"
        and (parts[1], parts[3]) in retired_skills
    )


def _check_modified_eval_file(
    reader: RepoReader, entry: DiffEntry, eval_root: str
) -> list[Weakening]:
    old_text = reader.read_base(entry.old_path)
    new_text = reader.read_head(entry.new_path)
    if old_text is None or new_text is None:
        return []
    prefix = eval_root + "/"
    inner = entry.new_path[len(prefix) :].split("/")
    if inner == ["evals.json"]:
        return check_evals_json_weakening(entry.new_path, old_text, new_text)
    if len(inner) == 3 and inner[1] == "graders" and inner[2].endswith(".md"):
        return []
    if len(inner) == 3 and inner[1] == "samples" and inner[2].endswith(".json"):
        return check_samples_json_weakening(entry.new_path, old_text, new_text)
    if len(inner) == 2 and inner[1] == "matchers.json":
        return check_matchers_json_weakening(entry.new_path, old_text, new_text)
    if is_rubric_file(entry.new_path):
        return [
            Weakening(entry.new_path, r)
            for r in compare_rubric_text("rubric", old_text, new_text)
        ]
    return []


def _record_deleted_entry(
    entry: DiffEntry,
    eroot: str,
    deleted_cases: set[str],
    touched_case_dirs: set[str],
) -> Weakening | None:
    case_dir = _case_dir_for_eval_file(entry.old_path, eroot)
    reason = _deleted_artifact_reason(entry.old_path, eroot)
    if reason == "deleted eval case" and case_dir is not None:
        deleted_cases.add(case_dir)
        return Weakening(entry.old_path, reason)
    if reason is not None:
        if case_dir is None or case_dir not in deleted_cases:
            return Weakening(entry.old_path, reason)
        return None
    if case_dir is not None and entry.old_path.endswith(".md"):
        touched_case_dirs.add(case_dir)
    return None


def _dedupe_weakenings(
    weakenings: list[Weakening], deleted_cases: set[str]
) -> list[Weakening]:
    filtered: list[Weakening] = []
    seen: set[tuple[str, str]] = set()
    deleted_prompts = {f"{cd}/prompt.md" for cd in deleted_cases}
    for w in weakenings:
        if w.reason == "deleted eval prompt" and w.path in deleted_prompts:
            continue
        key = (w.path, w.reason)
        if key not in seen:
            seen.add(key)
            filtered.append(w)
    return filtered


def _collect_plugin_weakenings(
    reader: RepoReader,
    eval_entries: list[tuple[DiffEntry, str]],
    retired_skills: set[tuple[str, str]],
) -> list[Weakening]:
    weakenings: list[Weakening] = []
    deleted_cases: set[str] = set()
    touched_case_dirs: set[str] = set()

    for entry, eroot in eval_entries:
        if entry.status == "D":
            if _is_retired_skill_eval(entry.old_path, retired_skills):
                continue
            item = _record_deleted_entry(entry, eroot, deleted_cases, touched_case_dirs)
            if item is not None:
                weakenings.append(item)
        elif entry.status in ("M", "R"):
            case_dir = _case_dir_for_eval_file(entry.new_path, eroot)
            if case_dir is not None and (
                entry.new_path.endswith("/case.yaml") or "/graders/" in entry.new_path
            ):
                touched_case_dirs.add(case_dir)
            weakenings.extend(_check_modified_eval_file(reader, entry, eroot))

    for case_dir in sorted(touched_case_dirs - deleted_cases):
        weakenings.extend(check_case_dir_weakening(reader, case_dir))

    return _dedupe_weakenings(weakenings, deleted_cases)


def _eval_artifact_role(rel_path: str, eval_root: str | None) -> str | None:
    if eval_root is None:
        return None
    prefix = eval_root + "/"
    if not rel_path.startswith(prefix):
        return None
    inner = rel_path[len(prefix) :].split("/")
    if inner == ["evals.json"]:
        return "evals-json"
    if len(inner) == 2 and inner[1] in ("case.yaml", "prompt.md", "matchers.json"):
        return inner[1]
    if len(inner) == 3 and inner[1] == "graders" and inner[2].endswith(".md"):
        return "grader"
    if len(inner) == 3 and inner[1] == "samples" and inner[2].endswith(".json"):
        return "sample"
    if is_rubric_file(rel_path):
        return "rubric"
    return None


def _classify_rename_entry(
    entry: DiffEntry,
    old_plugin: str | None,
    new_plugin: str | None,
    old_eval_dir: str | None,
    new_eval_dir: str | None,
) -> tuple[list[tuple[str, str]], list[tuple[str, DiffEntry, str]]]:
    inst_hits: list[tuple[str, str]] = []
    eval_hits: list[tuple[str, DiffEntry, str]] = []
    old_inst = is_instruction_path(entry.old_path)
    new_inst = is_instruction_path(entry.new_path)
    if (old_inst or new_inst) and not (
        old_inst and new_inst and entry.similarity == 100
    ):
        target_plugin = new_plugin or old_plugin
        if target_plugin is not None:
            inst_hits.append((target_plugin, entry.new_path))

    old_eroot = (
        eval_root_of(entry.old_path, old_eval_dir) if old_eval_dir is not None else None
    )
    new_eroot = (
        eval_root_of(entry.new_path, new_eval_dir) if new_eval_dir is not None else None
    )
    old_role = _eval_artifact_role(entry.old_path, old_eroot)
    new_role = _eval_artifact_role(entry.new_path, new_eroot)
    if old_plugin is not None and old_eroot is not None and old_role is not None:
        same_plugin = old_plugin == new_plugin
        same_role = same_plugin and old_role == new_role
        if not same_role:
            eval_hits.append(
                (
                    old_plugin,
                    DiffEntry("D", entry.old_path, entry.old_path, None),
                    old_eroot,
                )
            )
        elif old_role == "grader":
            old_cd = _case_dir_for_eval_file(entry.old_path, old_eroot)
            new_cd = (
                _case_dir_for_eval_file(entry.new_path, new_eroot)
                if new_eroot is not None
                else None
            )
            if old_cd != new_cd:
                eval_hits.append(
                    (
                        old_plugin,
                        DiffEntry("D", entry.old_path, entry.old_path, None),
                        old_eroot,
                    )
                )
            elif entry.similarity != 100:
                eval_hits.append((old_plugin, entry, old_eroot))
        elif entry.similarity != 100:
            eval_hits.append((old_plugin, entry, old_eroot))
    return inst_hits, eval_hits


@dataclass
class _DiffBuckets:
    retired_plugins: set[str]
    allowed_plugins: frozenset[str]
    inst_by_plugin: dict[str, set[str]]
    eval_by_plugin: dict[str, list[tuple[DiffEntry, str]]]
    eval_dir_cache: dict[str, str]


def _get_eval_dir(
    reader: RepoReader, buckets: _DiffBuckets, plugin: str | None
) -> str | None:
    if plugin is None:
        return None
    if plugin not in buckets.eval_dir_cache:
        buckets.eval_dir_cache[plugin] = resolve_eval_dir_name(reader, plugin)
    return buckets.eval_dir_cache[plugin]


def _is_active_plugin(buckets: _DiffBuckets, plugin: str | None) -> bool:
    return (
        plugin is not None
        and plugin not in buckets.retired_plugins
        and plugin not in buckets.allowed_plugins
    )


def _ingest_diff_entry(
    reader: RepoReader, entry: DiffEntry, buckets: _DiffBuckets
) -> None:
    old_plugin = plugin_of(entry.old_path)
    new_plugin = plugin_of(entry.new_path)
    if entry.status == "R":
        inst_hits, eval_hits = _classify_rename_entry(
            entry,
            old_plugin,
            new_plugin,
            _get_eval_dir(reader, buckets, old_plugin),
            _get_eval_dir(reader, buckets, new_plugin),
        )
        for p, path in inst_hits:
            if _is_active_plugin(buckets, p):
                buckets.inst_by_plugin[p].add(path)
        for p, ev_entry, eroot in eval_hits:
            if _is_active_plugin(buckets, p):
                buckets.eval_by_plugin[p].append((ev_entry, eroot))
        return

    plugin = new_plugin or old_plugin
    if not _is_active_plugin(buckets, plugin) or plugin is None:
        return
    eval_dir = _get_eval_dir(reader, buckets, plugin) or "evals"
    if is_instruction_path(entry.new_path) or is_instruction_path(entry.old_path):
        buckets.inst_by_plugin[plugin].add(entry.new_path)
        return
    eroot = eval_root_of(entry.new_path, eval_dir) or eval_root_of(
        entry.old_path, eval_dir
    )
    if eroot is not None:
        buckets.eval_by_plugin[plugin].append((entry, eroot))


def analyze_diff(
    reader: RepoReader,
    entries: list[DiffEntry],
    allowed_plugins: frozenset[str],
) -> list[PluginFindings]:
    retired_plugins, retired_skills = _collect_retirements(entries)
    buckets = _DiffBuckets(
        retired_plugins=retired_plugins,
        allowed_plugins=allowed_plugins,
        inst_by_plugin=collections.defaultdict(set),
        eval_by_plugin=collections.defaultdict(list),
        eval_dir_cache={},
    )
    for entry in entries:
        _ingest_diff_entry(reader, entry, buckets)

    findings: list[PluginFindings] = []
    shared = sorted(set(buckets.inst_by_plugin) & set(buckets.eval_by_plugin))
    for plugin in shared:
        weakenings = _collect_plugin_weakenings(
            reader, buckets.eval_by_plugin[plugin], retired_skills
        )
        if weakenings:
            findings.append(
                PluginFindings(
                    plugin=plugin,
                    instruction_paths=tuple(sorted(buckets.inst_by_plugin[plugin])),
                    weakenings=tuple(weakenings),
                )
            )
    return findings


def _parse_allowed_plugins(cli_values: list[str]) -> frozenset[str]:
    allowed: set[str] = set()
    env_val = os.environ.get("EVAL_GRADER_SEPARATION_ALLOW_PLUGINS", "")
    for raw in [env_val, *cli_values]:
        for item in raw.split(","):
            name = item.strip()
            if name:
                allowed.add(name)
    return frozenset(allowed)


def _format_findings(findings: list[PluginFindings]) -> str:
    lines: list[str] = []
    for pf in findings:
        lines.append(
            f"EVAL-GRADER SEPARATION VIOLATION: plugin '{pf.plugin}' modifies "
            f"skill/instruction file(s) and weakens/deletes eval coverage in the same diff:"
        )
        lines.extend(f"  instruction: {inst}" for inst in pf.instruction_paths)
        lines.extend(f"  eval weakening: {w.path}: {w.reason}" for w in pf.weakenings)
    lines.append(
        "Remediation: split into two separate PRs (land the skill/instruction change "
        "against unchanged evals, and refactor/retire eval cases or graders in a "
        "separate PR), or escalate for human review."
    )
    return "\n".join(lines)


def _build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        prog="check-eval-grader-separation.sh",
        description=(
            "Fail when a diff both modifies skill/instruction files and weakens or "
            "deletes eval cases, graders, assertions, rubrics, matchers, or samples "
            "within the same plugin."
        ),
    )
    parser.add_argument(
        "base_pos",
        nargs="?",
        metavar="base-ref",
        help="Git base commit or ref to diff against HEAD.",
    )
    parser.add_argument(
        "--base",
        dest="base_opt",
        metavar="REF",
        help="Git base commit or ref to diff against HEAD.",
    )
    parser.add_argument(
        "--root",
        default=None,
        help="Repository root directory (defaults to CHECK_DATA_ROOT or cwd).",
    )
    parser.add_argument(
        "--working-tree",
        action="store_true",
        help="Compare base against the current working tree instead of HEAD.",
    )
    parser.add_argument(
        "--allow-plugin",
        action="append",
        default=[],
        metavar="PLUGIN",
        help="Explicitly allow a reviewed plugin waiver (repeatable or comma-separated).",
    )
    return parser


def main(argv: list[str] | None = None) -> int:
    parser = _build_parser()
    try:
        ns = parser.parse_args(argv)
    except SystemExit as exc:
        code = exc.code if isinstance(exc.code, int) else 2
        return 0 if code == 0 else 2

    if ns.base_pos and ns.base_opt:
        die_env("pass either positional <base-ref> or --base <ref>, not both")
    base_ref = ns.base_opt or ns.base_pos
    if not base_ref:
        die_env("usage: check-eval-grader-separation.sh <base-ref> | --base <ref>")

    try:
        root = resolve_repo_root(ns.root)
        base_commit = resolve_base_commit(root, base_ref)
        entries = load_diff_entries(root, base_commit, working_tree=ns.working_tree)
        reader = RepoReader(root, base_commit, working_tree=ns.working_tree)
        allowed = _parse_allowed_plugins(ns.allow_plugin)
        findings = analyze_diff(reader, entries, allowed)
    except CheckEnvError as exc:
        die_env(str(exc))
    except ParseError as exc:
        print(f"check-eval-grader-separation: parse error: {exc}", file=sys.stderr)
        return 1

    if findings:
        print(_format_findings(findings), file=sys.stderr)
        return 1

    print(
        f"check-eval-grader-separation: {len(entries)} changed path(s) checked "
        f"against {base_ref}, 0 separation violations."
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
