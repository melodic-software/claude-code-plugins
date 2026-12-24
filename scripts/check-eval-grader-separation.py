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

if str(SCRIPT_DIR := Path(__file__).resolve().parent) not in sys.path:
    sys.path.insert(0, str(SCRIPT_DIR))

from eval_grader_weakening import (
    Weakening,
    check_evals_json_weakening,
    check_matchers_json_weakening,
    check_samples_json_weakening,
    compare_grader_dicts,
    compare_rubric_text,
    grader_body_signature,
    to_int,
)
from eval_grader_yaml import (
    ParseError,
    parse_frontmatter_mapping,
    parse_markdown_grader,
    parse_yaml_mapping,
)

INSTRUCTION_TOP_DIRS = frozenset({"agents", "commands", "reference", "context"})
SKILL_EXCLUDED_SUBDIRS = frozenset({"evals", "tests", "fixtures"})
EVAL_DIR_NAME_RE = re.compile(r"^[A-Za-z0-9][A-Za-z0-9._-]*$")
KNOWN_DIFF_STATUSES = frozenset({"A", "M", "D", "R", "C", "T"})
DEFAULT_RUNS = 3


class CheckEnvError(Exception):
    pass


@dataclass(frozen=True)
class DiffEntry:
    status: str
    old_path: str
    new_path: str
    similarity: int | None = None


@dataclass(frozen=True)
class EvalDiff:
    entry: DiffEntry
    old_eroot: str | None
    new_eroot: str | None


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
        # false-positive: an argument list, no shell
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


def _load_bundle_map(root: Path) -> dict[str, str]:
    manifest = root / "scripts/plugin-bundles.txt"
    if not manifest.is_file():
        return {}
    dest_to_src: dict[str, str] = {}
    by_canonical: dict[str, list[str]] = collections.defaultdict(list)
    for raw_line in manifest.read_text(encoding="utf-8", errors="replace").splitlines():
        line = raw_line.split("#", 1)[0].strip()
        if not line:
            continue
        fields = line.split()
        if len(fields) >= 2:
            dest_to_src[fields[1]] = fields[0]
            by_canonical[fields[0]].append(fields[1])
    for parts_rel in ("scripts/plugin-bundle-parts.txt", "scripts/shared-copy-parts.txt"):
        parts = root / parts_rel
        if not parts.is_file():
            continue
        for raw_line in parts.read_text(
            encoding="utf-8", errors="replace"
        ).splitlines():
            line = raw_line.split("#", 1)[0].strip()
            if not line:
                continue
            fields = line.split()
            if len(fields) >= 2:
                parent, part_src = fields[0], fields[1]
                part_name = Path(part_src).name
                for parent_dest in by_canonical.get(parent, ()):
                    dest_to_src[f"{Path(parent_dest).parent.as_posix()}/{part_name}"] = (
                        part_src
                    )
    return dest_to_src


def _strip_generated_banner(text: str) -> str:
    lines = text.splitlines(keepends=True)
    if not lines:
        return text
    start = 1 if lines[0].startswith("#!") else 0
    if (
        len(lines) >= start + 2
        and "GENERATED from " in lines[start]
        and "edit the canonical source" in lines[start + 1]
    ):
        return "".join(lines[:start] + lines[start + 2 :])
    return text


def _is_unchanged_migrated_copy(
    root: Path, base_commit: str, dest: str, canonical: str, *, working_tree: bool
) -> bool:
    base_raw = _run_git(root, ["show", f"{base_commit}:{dest}"], check=False)
    if not base_raw:
        return False
    if working_tree:
        head_file = root / canonical
        if not head_file.is_file():
            return False
        head_text = head_file.read_text(encoding="utf-8", errors="replace")
    else:
        head_raw = _run_git(root, ["show", f"HEAD:{canonical}"], check=False)
        if not head_raw:
            return False
        head_text = head_raw.decode("utf-8", errors="replace")
    base_text = _strip_generated_banner(base_raw.decode("utf-8", errors="replace"))
    return base_text == head_text


def load_diff_entries(
    root: Path, base_commit: str, *, working_tree: bool
) -> list[DiffEntry]:
    args = ["diff", "--name-status", "-M", "-z", base_commit]
    if not working_tree:
        args.append("HEAD")
    raw = _run_git(root, args)
    if not raw:
        return []
    bundle_map = _load_bundle_map(root)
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
            canonical = bundle_map.get(path)
            if (
                kind == "D"
                and canonical is not None
                and _is_unchanged_migrated_copy(
                    root, base_commit, path, canonical, working_tree=working_tree
                )
            ):
                continue
            entries.append(DiffEntry(kind, path, path, None))
    return entries


class RepoReader:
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
                    for p in target.rglob("*")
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


def resolve_eval_dir_name(reader: RepoReader, plugin: str, side: str) -> str:
    manifest_path = f"plugins/{plugin}/.claude-plugin/plugin.json"
    content = (
        reader.read_base(manifest_path)
        if side == "base"
        else reader.read_head(manifest_path)
    )
    if content:
        try:
            data = json.loads(content)
        except ValueError:
            return "evals"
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

    prompt_path = f"{case_dir}/prompt.md"
    prompt_text = read_fn(prompt_path)
    if prompt_text is not None:
        prompt_fm = parse_frontmatter_mapping(prompt_text, prompt_path)
        prompt_runs = to_int(prompt_fm.get("runs"))
        if prompt_runs is not None:
            runs = prompt_runs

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


def check_case_dir_weakening(
    reader: RepoReader, old_case_dir: str, new_case_dir: str
) -> list[Weakening]:
    weakenings: list[Weakening] = []
    base_graders, base_runs = _load_case_graders(reader, "base", old_case_dir)
    head_graders, head_runs = _load_case_graders(reader, "head", new_case_dir)
    case_path = f"{new_case_dir}/case.yaml"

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


def _parse_eval_artifact(
    rel_path: str, eval_root: str | None
) -> tuple[str, str | None] | None:
    if eval_root is None:
        return None
    prefix = eval_root + "/"
    if not rel_path.startswith(prefix):
        return None
    inner = rel_path[len(prefix) :].split("/")
    if inner == ["evals.json"]:
        return ("evals-json", None)
    if len(inner) >= 2 and inner[-1] in ("case.yaml", "prompt.md", "matchers.json"):
        case_dir = f"{eval_root}/{'/'.join(inner[:-1])}"
        return (inner[-1], case_dir)
    if len(inner) >= 3 and inner[-2] == "graders" and inner[-1].endswith(".md"):
        case_dir = f"{eval_root}/{'/'.join(inner[:-2])}"
        return ("grader", case_dir)
    if len(inner) >= 3 and inner[-2] == "samples" and inner[-1].endswith(".json"):
        case_dir = f"{eval_root}/{'/'.join(inner[:-2])}"
        return ("sample", case_dir)
    if is_rubric_file(rel_path):
        return ("rubric", None)
    return None


def _case_dir_for_eval_file(rel_path: str, eval_root: str) -> str | None:
    parsed = _parse_eval_artifact(rel_path, eval_root)
    if parsed is None:
        return None
    role, case_dir = parsed
    return (
        case_dir
        if role in ("case.yaml", "prompt.md", "matchers.json", "grader")
        else None
    )


DELETED_ROLE_REASONS = {
    "evals-json": "deleted legacy eval suite",
    "case.yaml": "deleted eval case",
    "prompt.md": "deleted eval prompt",
    "matchers.json": "deleted matcher spec",
    "sample": "deleted grader samples",
    "rubric": "deleted eval rubric",
}


def _deleted_artifact_reason(rel_path: str, eval_root: str) -> str | None:
    parsed = _parse_eval_artifact(rel_path, eval_root)
    if parsed is None:
        return None
    return DELETED_ROLE_REASONS.get(parsed[0])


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


def _check_modified_eval_file(reader: RepoReader, ev: EvalDiff) -> list[Weakening]:
    eroot = ev.new_eroot or ev.old_eroot
    parsed = _parse_eval_artifact(ev.entry.new_path, eroot)
    if parsed is None:
        return []
    old_text = reader.read_base(ev.entry.old_path)
    new_text = reader.read_head(ev.entry.new_path)
    if old_text is None or new_text is None:
        return []
    role, _ = parsed
    if role == "evals-json":
        return check_evals_json_weakening(ev.entry.new_path, old_text, new_text)
    if role == "sample":
        return check_samples_json_weakening(ev.entry.new_path, old_text, new_text)
    if role == "matchers.json":
        return check_matchers_json_weakening(ev.entry.new_path, old_text, new_text)
    if role == "rubric":
        return [
            Weakening(ev.entry.new_path, r)
            for r in compare_rubric_text("rubric", old_text, new_text)
        ]
    return []


def _record_deleted_entry(
    entry: DiffEntry,
    eroot: str,
    deleted_cases: set[str],
    case_renames: dict[str, str],
    touched_case_pairs: set[tuple[str, str]],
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
        touched_case_pairs.add((case_dir, case_renames.get(case_dir, case_dir)))
    return None


def _is_case_definition_path(rel_path: str) -> bool:
    return rel_path.endswith(("/case.yaml", "/prompt.md")) or "/graders/" in rel_path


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


def _collect_case_renames(eval_diffs: list[EvalDiff]) -> dict[str, str]:
    case_renames: dict[str, str] = {}
    for ev in eval_diffs:
        if ev.entry.status != "R" or not ev.old_eroot or not ev.new_eroot:
            continue
        old_role = _eval_artifact_role(ev.entry.old_path, ev.old_eroot)
        new_role = _eval_artifact_role(ev.entry.new_path, ev.new_eroot)
        if old_role not in ("case.yaml", "prompt.md") or old_role != new_role:
            continue
        old_cd = _case_dir_for_eval_file(ev.entry.old_path, ev.old_eroot)
        new_cd = _case_dir_for_eval_file(ev.entry.new_path, ev.new_eroot)
        if old_cd and new_cd and old_cd != new_cd:
            case_renames[old_cd] = new_cd
    return case_renames


def _record_modified_case_pair(
    ev: EvalDiff,
    case_renames: dict[str, str],
    touched_case_pairs: set[tuple[str, str]],
) -> None:
    if not (
        _is_case_definition_path(ev.entry.old_path)
        or _is_case_definition_path(ev.entry.new_path)
    ):
        return
    old_cd = (
        _case_dir_for_eval_file(ev.entry.old_path, ev.old_eroot)
        if ev.old_eroot
        else None
    )
    if old_cd:
        touched_case_pairs.add((old_cd, case_renames.get(old_cd, old_cd)))
        return
    new_cd = (
        _case_dir_for_eval_file(ev.entry.new_path, ev.new_eroot)
        if ev.new_eroot
        else None
    )
    if new_cd:
        touched_case_pairs.add((new_cd, new_cd))


def _case_existed_at_base(reader: RepoReader, case_dir: str) -> bool:
    return (
        reader.read_base(f"{case_dir}/case.yaml") is not None
        or reader.read_base(f"{case_dir}/prompt.md") is not None
    )


def _record_added_case_file(
    reader: RepoReader,
    ev: EvalDiff,
    touched_case_pairs: set[tuple[str, str]],
) -> None:
    if not ev.new_eroot or not _is_case_definition_path(ev.entry.new_path):
        return
    new_cd = _case_dir_for_eval_file(ev.entry.new_path, ev.new_eroot)
    if new_cd and _case_existed_at_base(reader, new_cd):
        touched_case_pairs.add((new_cd, new_cd))


def _collect_plugin_weakenings(
    reader: RepoReader,
    eval_diffs: list[EvalDiff],
    retired_skills: set[tuple[str, str]],
    preserved_base_paths: frozenset[str] = frozenset(),
) -> list[Weakening]:
    weakenings: list[Weakening] = []
    deleted_cases: set[str] = set()
    touched_case_pairs: set[tuple[str, str]] = set()
    case_renames = _collect_case_renames(eval_diffs)

    for ev in eval_diffs:
        status = ev.entry.status
        if status == "D":
            if (
                ev.old_eroot is None
                or ev.entry.old_path in preserved_base_paths
                or _is_retired_skill_eval(ev.entry.old_path, retired_skills)
            ):
                continue
            item = _record_deleted_entry(
                ev.entry,
                ev.old_eroot,
                deleted_cases,
                case_renames,
                touched_case_pairs,
            )
            if item is not None:
                weakenings.append(item)
        elif status == "T":
            role = _eval_artifact_role(
                ev.entry.old_path, ev.old_eroot
            ) or _eval_artifact_role(ev.entry.new_path, ev.new_eroot)
            if role is not None:
                weakenings.append(
                    Weakening(
                        ev.entry.new_path,
                        "changed eval artifact file type (symlink/mode replacement)",
                    )
                )
        elif status == "A":
            _record_added_case_file(reader, ev, touched_case_pairs)
        elif status in ("M", "R"):
            _record_modified_case_pair(ev, case_renames, touched_case_pairs)
            weakenings.extend(_check_modified_eval_file(reader, ev))

    for old_cd, new_cd in sorted(touched_case_pairs):
        if old_cd not in deleted_cases:
            weakenings.extend(check_case_dir_weakening(reader, old_cd, new_cd))

    return _dedupe_weakenings(weakenings, deleted_cases)


def _eval_artifact_role(rel_path: str, eval_root: str | None) -> str | None:
    parsed = _parse_eval_artifact(rel_path, eval_root)
    return parsed[0] if parsed is not None else None


@dataclass
class _DiffBuckets:
    retired_plugins: set[str]
    allowed_plugins: frozenset[str]
    inst_by_plugin: dict[str, set[str]]
    eval_by_plugin: dict[str, list[EvalDiff]]
    eval_dir_cache: dict[tuple[str, str], str]


def _get_eval_dir(
    reader: RepoReader, buckets: _DiffBuckets, plugin: str | None, side: str
) -> str | None:
    if plugin is None:
        return None
    key = (plugin, side)
    if key not in buckets.eval_dir_cache:
        buckets.eval_dir_cache[key] = resolve_eval_dir_name(reader, plugin, side)
    return buckets.eval_dir_cache[key]


def _is_active_plugin(buckets: _DiffBuckets, plugin: str | None) -> bool:
    return (
        plugin is not None
        and plugin not in buckets.retired_plugins
        and plugin not in buckets.allowed_plugins
    )


def _ingest_rename_entry(
    reader: RepoReader, entry: DiffEntry, buckets: _DiffBuckets
) -> None:
    old_plugin = plugin_of(entry.old_path)
    new_plugin = plugin_of(entry.new_path)
    old_inst = is_instruction_path(entry.old_path)
    new_inst = is_instruction_path(entry.new_path)
    if (old_inst or new_inst) and not (
        old_inst and new_inst and entry.similarity == 100
    ):
        target_plugin = new_plugin or old_plugin
        if _is_active_plugin(buckets, target_plugin) and target_plugin is not None:
            buckets.inst_by_plugin[target_plugin].add(entry.new_path)

    old_eval_dir = _get_eval_dir(reader, buckets, old_plugin, "base")
    new_eval_dir = _get_eval_dir(reader, buckets, new_plugin, "head")
    old_eroot = eval_root_of(entry.old_path, old_eval_dir) if old_eval_dir else None
    new_eroot = eval_root_of(entry.new_path, new_eval_dir) if new_eval_dir else None
    old_role = _eval_artifact_role(entry.old_path, old_eroot)
    new_role = _eval_artifact_role(entry.new_path, new_eroot)
    if (
        old_plugin is None
        or old_eroot is None
        or old_role is None
        or not _is_active_plugin(buckets, old_plugin)
    ):
        return

    if old_plugin != new_plugin or old_role != new_role:
        synthetic_del = DiffEntry("D", entry.old_path, entry.old_path, None)
        buckets.eval_by_plugin[old_plugin].append(
            EvalDiff(synthetic_del, old_eroot, None)
        )
        return

    buckets.eval_by_plugin[old_plugin].append(EvalDiff(entry, old_eroot, new_eroot))


def _ingest_diff_entry(
    reader: RepoReader, entry: DiffEntry, buckets: _DiffBuckets
) -> None:
    if entry.status not in KNOWN_DIFF_STATUSES:
        raise CheckEnvError(
            f"unexpected git diff status '{entry.status}' for {entry.new_path}"
        )
    if entry.status == "R":
        _ingest_rename_entry(reader, entry, buckets)
        return

    old_plugin = plugin_of(entry.old_path)
    new_plugin = plugin_of(entry.new_path)
    plugin = new_plugin or old_plugin
    if not _is_active_plugin(buckets, plugin) or plugin is None:
        return

    if is_instruction_path(entry.new_path) or is_instruction_path(entry.old_path):
        buckets.inst_by_plugin[plugin].add(entry.new_path)
        return

    base_dir = _get_eval_dir(reader, buckets, plugin, "base") or "evals"
    head_dir = _get_eval_dir(reader, buckets, plugin, "head") or "evals"
    old_eroot = eval_root_of(entry.old_path, base_dir)
    new_eroot = eval_root_of(entry.new_path, head_dir)
    if old_eroot is not None or new_eroot is not None:
        buckets.eval_by_plugin[plugin].append(EvalDiff(entry, old_eroot, new_eroot))


def _check_eval_dir_repoint(
    reader: RepoReader, plugin: str, base_dir: str, head_dir: str
) -> tuple[list[Weakening], frozenset[str]]:
    base_root = f"plugins/{plugin}/{base_dir}"
    head_root = f"plugins/{plugin}/{head_dir}"
    base_files = reader.list_dir("base", base_root)
    head_files = set(reader.list_dir("head", head_root))
    base_artifacts = [
        p for p in base_files if _eval_artifact_role(p, base_root) is not None
    ]
    if not base_artifacts:
        return [], frozenset()
    weakenings: list[Weakening] = []
    preserved: set[str] = set()
    missing = 0
    checked_cases: set[str] = set()
    for bp in base_artifacts:
        rel = bp[len(base_root) + 1 :]
        hp = f"{head_root}/{rel}"
        if hp not in head_files:
            missing += 1
            continue
        preserved.add(bp)
        synthetic_move = EvalDiff(
            DiffEntry("R", bp, hp, None),
            base_root,
            head_root,
        )
        weakenings.extend(_check_modified_eval_file(reader, synthetic_move))
        case_dir = _case_dir_for_eval_file(bp, base_root)
        if case_dir and case_dir not in checked_cases:
            checked_cases.add(case_dir)
            new_cd = f"{head_root}/{case_dir[len(base_root) + 1 :]}"
            weakenings.extend(check_case_dir_weakening(reader, case_dir, new_cd))
    if missing:
        weakenings.append(
            Weakening(
                f"plugins/{plugin}/.claude-plugin/plugin.json",
                f"repointed experimental.evals ({base_dir} -> {head_dir}) "
                f"dropping {missing} eval artifact(s)",
            )
        )
    return weakenings, frozenset(preserved)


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
    for plugin in sorted(buckets.inst_by_plugin):
        weakenings: list[Weakening] = []
        preserved_base: frozenset[str] = frozenset()
        base_dir = _get_eval_dir(reader, buckets, plugin, "base") or "evals"
        head_dir = _get_eval_dir(reader, buckets, plugin, "head") or "evals"
        if base_dir != head_dir:
            repoint_w, preserved_base = _check_eval_dir_repoint(
                reader, plugin, base_dir, head_dir
            )
            weakenings.extend(repoint_w)
        if plugin in buckets.eval_by_plugin:
            weakenings.extend(
                _collect_plugin_weakenings(
                    reader,
                    buckets.eval_by_plugin[plugin],
                    retired_skills,
                    preserved_base,
                )
            )
        weakenings = _dedupe_weakenings(weakenings, set())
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
        "against unchanged evals, and refactor or retire eval cases/graders in a "
        "separate PR)."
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
        help=(
            "Local verification override only (CI enforces strict separation); "
            "repeatable or comma-separated; also reads EVAL_GRADER_SEPARATION_ALLOW_PLUGINS."
        ),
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
