from __future__ import annotations

import functools
import os
import re
import shutil
import subprocess
from collections.abc import Sequence
from pathlib import Path
from typing import TYPE_CHECKING, Any, NamedTuple, cast

import case_text
import diff_hunks
import no_run_text
import suite_refs

MIN_PYTHON = (3, 10)

if TYPE_CHECKING:
    CutGroups = list[tuple[str, frozenset[str]]] | None
    Key = tuple[str, str]

DESC_TOKEN_RE = re.compile(r"\w+|[^\w\s]")
LIST_ITEM_RE = re.compile(r"^\s*(?:[-*+]|\d+[.)])\s+")
FLAG_CLAUSE_RE = re.compile(r"With\s+(.*?),(?!\s*`)")
FLAG_RE = re.compile(r"`(--[A-Za-z0-9][\w-]*)")

SCRIPT_EXTENSIONS = frozenset(
    [
        ".py",
        ".sh",
        ".bash",
        ".zsh",
        ".mjs",
        ".js",
        ".cjs",
        ".ts",
        ".mts",
        ".cts",
        ".ps1",
        ".psm1",
        ".bat",
        ".cmd",
        ".rb",
        ".pl",
        ".go",
    ]
)
PLUGIN_WIDE_FILES = frozenset(
    [
        ".mcp.json",
        "plugin.json",
        ".claude-plugin/plugin.json",
        ".claude-plugin/marketplace.json",
        "settings.json",
        ".claude/settings.json",
    ]
)
PLUGIN_WIDE_DIRS = frozenset(["hooks"])
DESCRIPTION_KEYS = ("description", "when_to_use")


validate_cases = suite_refs.validate_cases
case_covers: Any = validate_cases.case_covers
DIRNAME_INNER_RE = suite_refs.DIRNAME_INNER_RE
HIDDEN_SCRIPT_EXTS = suite_refs.HIDDEN_SCRIPT_EXTS
CutHunkOptions = diff_hunks.CutHunkOptions
parse_case_yaml_text = suite_refs.parse_case_yaml_text
read_text_safe = suite_refs.read_text_safe
extract_relative_paths = suite_refs.extract_relative_paths
case_suite_files = suite_refs.case_suite_files
_norm_path = suite_refs.norm_path
cases_citing_suite_file = suite_refs.cases_citing_suite_file


def run_git(repo_dir: str, *args: str) -> subprocess.CompletedProcess[str]:
    git = shutil.which("git") or "git"
    return subprocess.run(  # noqa: S603  # false-positive: no shell, and only this file names the program, https://docs.astral.sh/ruff/rules/subprocess-without-shell-equals-true/
        [git, "-C", repo_dir, "-c", "core.quotepath=false", *list(args)],
        capture_output=True,
        text=True,
        encoding="utf-8",
        errors="replace",
    )


def resolve_repo_root(repo_dir: str) -> str | None:
    done = run_git(repo_dir, "rev-parse", "--show-toplevel")
    if done.returncode != 0:
        return None
    root = done.stdout.rstrip("\r\n")
    return str(Path(root).resolve()) if root else None


@functools.lru_cache(maxsize=256)
def resolve_merge_base(repo_root: str, diff_base: str) -> str | None:
    verify = run_git(
        repo_root, "rev-parse", "--verify", "--quiet", diff_base + "^{commit}"
    )
    if verify.returncode != 0:
        return None
    base = run_git(repo_root, "merge-base", diff_base, "HEAD")
    if base.returncode != 0:
        return None
    sha = base.stdout.strip()
    return sha or None


def has_uncommitted_plugin_changes(repo_root: str) -> bool | None:
    done = run_git(repo_root, "status", "--porcelain", "-z", "--", "plugins")
    if done.returncode != 0:
        return None
    return bool(done.stdout)


def changed_entries(
    repo_root: str, diff_base: str
) -> list[tuple[str, str, str | None]] | None:
    done = run_git(
        repo_root,
        "diff",
        "--name-status",
        "-M",
        "-z",
        diff_base + "...HEAD",
        "--",
    )
    if done.returncode != 0:
        return None
    tokens = done.stdout.split("\0")
    if tokens and tokens[-1] == "":
        tokens.pop()
    entries = []
    index = 0
    while index < len(tokens):
        status = tokens[index]
        index += 1
        if not status:
            continue
        code = status[0]
        if code in ("R", "C"):
            if index + 1 < len(tokens):
                entries.append((code, tokens[index], tokens[index + 1]))
                index += 2
        elif index < len(tokens):
            entries.append((code, tokens[index], None))
            index += 1
    return entries


@functools.lru_cache(maxsize=256)
def git_show(repo_root: str, rev: str, rel_path: str) -> str | None:
    done = run_git(repo_root, "show", f"{rev}:{rel_path}")
    if done.returncode != 0:
        return None
    return done.stdout


def line_flags(text):
    lines = text.splitlines()
    flags = [frozenset()] * len(lines)

    def starts_block(index):
        prev, line = lines[index - 1].strip(), lines[index]
        return (
            not prev
            or not line.strip()
            or prev.startswith("#")
            or line.lstrip().startswith("#")
            or LIST_ITEM_RE.match(line)
        )

    starts = [i for i in range(len(lines)) if i == 0 or starts_block(i)]
    for idx, start in enumerate(starts):
        end = starts[idx + 1] if idx + 1 < len(starts) else len(lines)
        block = " ".join(part.strip() for part in lines[start:end])
        clause = FLAG_CLAUSE_RE.match(LIST_ITEM_RE.sub("", block, count=1))
        if clause and FLAG_RE.search(clause.group(1)):
            found = frozenset(FLAG_RE.findall(clause.group(1)))
            flags[start:end] = [found] * (end - start)
    return flags


def _hunk_neighbors(start, count):
    before = start - 2 if count else start - 1
    return before, before + count + 1


def _span_flags(lines, flags, first, count):
    found = set()
    for index in range(first - 1, min(first - 1 + count, len(lines))):
        if not lines[index].strip():
            continue
        if not flags[index]:
            return None
        found.update(flags[index])
    return found


def _neighbor_flags(base, head, hunk):
    base_lines, base_flags = base
    head_lines, head_flags = head
    old_start, old_count, new_start, new_count = hunk
    old_before, old_after = _hunk_neighbors(old_start, old_count)
    new_before, new_after = _hunk_neighbors(new_start, new_count)
    found = set()
    for old_index, new_index in ((old_before, new_before), (old_after, new_after)):
        if (
            not (0 <= old_index < len(base_lines) and 0 <= new_index < len(head_lines))
            or not head_lines[new_index].strip()
        ):
            continue
        old_flags, new_flags = base_flags[old_index], head_flags[new_index]
        if old_flags == new_flags:
            continue
        if not old_flags or not new_flags:
            return None
        found.update(old_flags | new_flags)
    return found


def cut_hunks_flags(base_text, head_text, hunks):
    base_flags, head_flags = line_flags(base_text), line_flags(head_text)
    base_lines, head_lines = base_text.splitlines(), head_text.splitlines()
    base, head = (base_lines, base_flags), (head_lines, head_flags)
    found = set()
    for hunk in hunks:
        old_start, old_count, new_start, new_count = hunk
        for side_flags in (
            _span_flags(base_lines, base_flags, old_start, old_count),
            _span_flags(head_lines, head_flags, new_start, new_count),
            _neighbor_flags(base, head, hunk),
        ):
            if side_flags is None:
                return None
            found.update(side_flags)
    return frozenset(found) or None


def _markdown_literal_lines(rel_path, base_text):
    if not rel_path.endswith(".md"):
        return None
    return case_text.literal_line_numbers(base_text) | frozenset(
        range(1, _frontmatter_end_line(base_text) + 1)
    )


@functools.lru_cache(maxsize=256)
def _diff_text(repo_root, *sides):
    done = run_git(repo_root, "diff", "-U0", *sides)
    return done.stdout if done.returncode == 0 else None


def diff_cut_hunks(
    repo_root,
    diff_base,
    rel_path,
    options=diff_hunks.DEFAULT_OPTIONS,
):
    diff = _file_diff(repo_root, diff_base, rel_path, options)
    return None if diff is None else diff_hunks.cut_hunks(*diff)


def _file_diff(repo_root, diff_base, rel_path, options, old_path=None):
    merge_base = resolve_merge_base(repo_root, diff_base)
    sides = (
        (f"{merge_base}:{old_path}", f"HEAD:{rel_path}")
        if old_path
        else ("--no-renames", diff_base + "...HEAD", "--", rel_path)
    )
    diff_text = _diff_text(repo_root, *sides)
    if diff_text is None:
        return None
    base = git_show(repo_root, merge_base, old_path or rel_path) or ""
    return diff_text, options._replace(
        comment_style=no_run_text.comment_style(rel_path, base),
        literal_lines=_markdown_literal_lines(rel_path, base),
    )


def adds_instruction_text(
    repo_root: str,
    diff_base: str,
    merge_base: str,
    rel_path: str,
    old_path: str | None = None,
) -> bool:
    if not rel_path.endswith(".md") or git_show(repo_root, "HEAD", rel_path) is None:
        return False
    base = git_show(repo_root, merge_base, old_path or rel_path) or ""
    skip_ranges = (
        no_run_text.no_run_section_lines(base) if rel_path.endswith("/SKILL.md") else ()
    )
    diff = _file_diff(
        repo_root,
        diff_base,
        rel_path,
        CutHunkOptions(
            skip_old_lines_upto=_frontmatter_end_line(base),
            skip_old_ranges=skip_ranges,
        ),
        old_path,
    )
    return diff is not None and diff_hunks.adds_words(*diff)


def _is_json_layout_change(
    repo_root: str, merge_base: str | None, rel_path: str
) -> bool:
    if merge_base is None or not rel_path.endswith(".json"):
        return False
    base = git_show(repo_root, merge_base, rel_path)
    head = git_show(repo_root, "HEAD", rel_path)
    return (
        base is not None
        and head is not None
        and no_run_text.is_json_layout_change(base, head)
    )


def diff_has_cut(repo_root: str, diff_base: str, rel_path: str) -> bool:
    merge_base = resolve_merge_base(repo_root, diff_base)
    if _is_json_layout_change(repo_root, merge_base, rel_path):
        return False
    cuts = diff_cut_hunks(repo_root, diff_base, rel_path)
    return cuts is None or bool(cuts)


def diff_blobs_has_cut(
    repo_root: str, merge_base: str, old_path: str, new_path: str
) -> bool:
    diff_text = _diff_text(repo_root, f"{merge_base}:{old_path}", f"HEAD:{new_path}")
    if diff_text is None:
        return True
    base = git_show(repo_root, merge_base, old_path) or ""
    return diff_hunks.has_cut_hunks(
        diff_text,
        CutHunkOptions(
            comment_style=no_run_text.comment_style(new_path, base),
        ),
    )


def _frontmatter_end_line(text):
    lines = text.splitlines()
    if not lines or lines[0].strip() != "---":
        return 0
    for index in range(1, len(lines)):
        if lines[index].strip() == "---":
            return index + 1
    return 0


def split_frontmatter_loose(text: str) -> tuple[str | None, str]:
    end = _frontmatter_end_line(text)
    if not end:
        return None, text
    lines = text.splitlines()
    return "\n".join(lines[1 : end - 1]), "\n".join(lines[end:])


def _unquote_scalar(raw):
    text = raw.strip()
    if len(text) >= 2 and text[0] == text[-1] and text[0] in ("'", '"'):
        return text[1:-1]
    return text


def _parse_frontmatter_loose(block):
    if block is None:
        return {}
    try:
        parsed = validate_cases.parse_yaml(block)
        if isinstance(parsed, dict):
            return parsed
    except validate_cases.ParseError:
        pass
    data = {}
    lines = block.splitlines()
    index = 0
    while index < len(lines):
        raw = lines[index]
        if not raw.strip() or raw.lstrip().startswith("#") or raw.startswith(" "):
            index += 1
            continue
        match = validate_cases.KEY_LINE.match(raw)
        if not match:
            index += 1
            continue
        key = match.group(1)
        inline = (match.group(2) or "").strip()
        index += 1
        if inline in ("", ">", ">-", "|", "|-"):
            collected = []
            while index < len(lines) and (
                not lines[index].strip() or lines[index].startswith(" ")
            ):
                if lines[index].strip():
                    collected.append(lines[index].strip())
                index += 1
            data[key] = " ".join(collected)
        else:
            data[key] = _unquote_scalar(inline)
    return data


def _is_subsequence(old_tokens, new_tokens):
    it = iter(new_tokens)
    return all(token in it for token in old_tokens)


def is_no_run_file_change(
    repo_root: str, merge_base: str, rel_path: str, hidden: bool = False
) -> bool:
    if _is_json_layout_change(repo_root, merge_base, rel_path):
        return True
    done = run_git(
        repo_root, "diff", "-U0", f"{merge_base}:{rel_path}", f"HEAD:{rel_path}"
    )
    if done.returncode != 0:
        return False
    hunks = no_run_text.raw_hunks(done.stdout)
    style = no_run_text.comment_style(
        rel_path,
        git_show(repo_root, merge_base, rel_path) or "",
        hidden,
        parse_case_yaml_text,
    )
    return bool(hunks) and all(
        no_run_text.hunk_is_no_run(old, new, style, int(header.group(1)))
        for header, old, new in hunks
    )


def _classify_description_change(base_fm, head_fm, plugins=frozenset()):
    status = None
    for key in DESCRIPTION_KEYS:
        old_val = base_fm.get(key)
        new_val = head_fm.get(key)
        if old_val == new_val:
            continue
        if old_val is None and new_val is not None:
            key_status = "additive"
        elif new_val is None:
            key_status = "cut"
        elif no_run_text.is_routing_only_change(
            str(old_val), str(new_val), plugins
        ) or case_text.is_case_or_emphasis_only(str(old_val), str(new_val)):
            key_status = "exempt"
        else:
            old_tokens = DESC_TOKEN_RE.findall(str(old_val))
            new_tokens = DESC_TOKEN_RE.findall(str(new_val))
            key_status = (
                "additive" if _is_subsequence(old_tokens, new_tokens) else "cut"
            )
        if key_status == "cut":
            return "cut"
        if status != "additive":
            status = key_status
    return status


def _classify_other_frontmatter(base_fm, head_fm):
    base_other = {k: v for k, v in base_fm.items() if k not in DESCRIPTION_KEYS}
    head_other = {k: v for k, v in head_fm.items() if k not in DESCRIPTION_KEYS}
    if base_other == head_other:
        return None
    if any(head_other.get(key) != value for key, value in base_other.items()):
        return "cut"
    return "additive"


def _skill_md_cut_hunks(repo_root, diff_base, rel_path, base_text):
    return diff_cut_hunks(
        repo_root,
        diff_base,
        rel_path,
        CutHunkOptions(
            skip_old_lines_upto=_frontmatter_end_line(base_text),
            skip_old_ranges=no_run_text.no_run_section_lines(base_text),
            allow_heading_renames=True,
        ),
    )


def classify_skill_md(
    repo_root: str, diff_base: str, merge_base: str, rel_path: str
) -> tuple[str | None, str | None, frozenset[str] | None]:
    base_text = git_show(repo_root, merge_base, rel_path)
    head_text = git_show(repo_root, "HEAD", rel_path)
    if head_text is None:
        base_fm = _parse_frontmatter_loose(split_frontmatter_loose(base_text or "")[0])
        desc = "cut" if any(k in base_fm for k in DESCRIPTION_KEYS) else None
        return "cut", desc, None
    if base_text is None:
        head_fm = _parse_frontmatter_loose(split_frontmatter_loose(head_text)[0])
        desc = "additive" if any(k in head_fm for k in DESCRIPTION_KEYS) else None
        return "additive", desc, None

    base_fm_raw, base_body = split_frontmatter_loose(base_text)
    head_fm_raw, head_body = split_frontmatter_loose(head_text)
    base_fm = _parse_frontmatter_loose(base_fm_raw)
    head_fm = _parse_frontmatter_loose(head_fm_raw)

    plugin_dir = Path(repo_root) / "plugins"
    plugins = (
        frozenset(p.name for p in plugin_dir.iterdir())
        if plugin_dir.is_dir()
        else frozenset()
    )
    desc_class = _classify_description_change(base_fm, head_fm, plugins)
    other_fm_class = _classify_other_frontmatter(base_fm, head_fm)

    body_class = None
    cut_flags = None
    if base_body != head_body:
        cuts = _skill_md_cut_hunks(repo_root, diff_base, rel_path, base_text)
        body_class = "cut" if cuts is None or cuts else "additive"
        if cuts and other_fm_class != "cut":
            cut_flags = cut_hunks_flags(base_text, head_text, cuts)

    if "cut" in (body_class, other_fm_class):
        combined_body = "cut"
    elif "additive" in (body_class, other_fm_class):
        combined_body = "additive"
    else:
        combined_body = None
    return combined_body, desc_class, cut_flags


def _comment_lines(text):
    found, lines = [], text.splitlines()
    for line in lines:
        stripped = line.strip()
        start, open_quote = (
            (None, False)
            if stripped.startswith("#")
            else no_run_text.yaml_comment_scan(line)
        )
        if open_quote:
            return [line.strip() for line in lines if "#" in line]
        if stripped.startswith("#") or start is not None:
            found.append(stripped if start is None else line[start:])
    return found


def _without_description(fields):
    return {key: value for key, value in fields.items() if key != "description"}


def is_description_only_case_edit(
    repo_root: str, merge_base: str, rel_path: str, filename: str
) -> bool:
    base_text = git_show(repo_root, merge_base, rel_path)
    head_text = git_show(repo_root, "HEAD", rel_path)
    if base_text is None or head_text is None:
        return False
    try:
        if filename == "case.yaml":
            base_doc = parse_case_yaml_text(base_text)
            head_doc = parse_case_yaml_text(head_text)
            if not isinstance(base_doc, dict) or not isinstance(head_doc, dict):
                return False
            return _without_description(base_doc) == _without_description(
                head_doc
            ) and _comment_lines(base_text) == _comment_lines(head_text)
        if filename == "prompt.md":
            base_fm_raw, base_body = validate_cases.split_markdown(base_text)
            head_fm_raw, head_body = validate_cases.split_markdown(head_text)
            if base_body != head_body or base_fm_raw is None or head_fm_raw is None:
                return False
            base_fm = validate_cases.parse_yaml(base_fm_raw)
            head_fm = validate_cases.parse_yaml(head_fm_raw)
            return _without_description(base_fm) == _without_description(head_fm)
    except validate_cases.ParseError:
        return False
    return False


def _iter_skill_files(repo_root, plugin_filter=None):
    plugins_dir = Path(repo_root) / "plugins"
    if not plugins_dir.is_dir():
        return
    plugins = (
        [plugin_filter]
        if plugin_filter
        else sorted(p.name for p in plugins_dir.iterdir())
    )
    for plugin in plugins:
        skills_dir = plugins_dir / plugin / "skills"
        if not skills_dir.is_dir():
            continue
        for skill_path in sorted(skills_dir.iterdir(), key=lambda p: p.name):
            skill = skill_path.name
            if not skill_path.is_dir() or skill.startswith("."):
                continue
            skill_dir = str(skill_path)
            for dirpath, dirnames, filenames in os.walk(skill_dir):
                dirnames[:] = sorted(
                    d
                    for d in dirnames
                    if d not in ("evals", "node_modules", "__pycache__")
                    and not d.startswith(".")
                )
                for filename in sorted(filenames):
                    if filename.startswith("."):
                        continue
                    yield plugin, skill, skill_dir, str(Path(dirpath) / filename)


def _build_file_citation_patterns(plugin, rel_in_plugin):
    plugin_root_re = re.compile(
        r"\$\{CLAUDE_PLUGIN_ROOT\}/" + re.escape(rel_in_plugin) + r"(?![\w./-])"
    )
    repo_path_re = re.compile(
        r"(?<![\w/-])plugins/"
        + re.escape(plugin)
        + r"/"
        + re.escape(rel_in_plugin)
        + r"(?![\w./-])"
    )
    bare_re = re.compile(r"(?<![\w/.-])" + re.escape(rel_in_plugin) + r"(?![\w./-])")
    return plugin_root_re, repo_path_re, bare_re


class _PluginFileTarget(NamedTuple):
    plugin: str
    rel_in_plugin: str
    target_abs: str
    patterns: tuple[Any, Any, Any]


def _plugin_file_target(repo_root, plugin, rel_in_plugin):
    return _PluginFileTarget(
        plugin=plugin,
        rel_in_plugin=rel_in_plugin,
        target_abs=_norm_path(
            str(Path(repo_root) / "plugins" / plugin / rel_in_plugin)
        ),
        patterns=_build_file_citation_patterns(plugin, rel_in_plugin),
    )


def _text_cites_plugin_file(text, fpath, p_name, skill_dir, target: _PluginFileTarget):
    if target.rel_in_plugin.rsplit("/", 1)[-1] not in text:
        return False
    plugin_root_re, repo_path_re, bare_re = target.patterns
    if repo_path_re.search(text):
        return True
    if p_name == target.plugin and plugin_root_re.search(text):
        return True
    base_dir = Path(fpath).parent
    for token in extract_relative_paths(text):
        if _norm_path(str(base_dir / token)) == target.target_abs:
            return True
    if p_name == target.plugin and bare_re.search(text):
        local_shadow = Path(skill_dir).joinpath(*target.rel_in_plugin.split("/"))
        if not local_shadow.exists():
            return True
    return False


def _skills_matching(repo_root, matches):
    matched = set()
    for plugin, skill, skill_dir, fpath in _iter_skill_files(repo_root):
        if (plugin, skill) in matched:
            continue
        text = read_text_safe(fpath)
        if text and matches(text, fpath, plugin, skill_dir):
            matched.add((plugin, skill))
    return matched


def _plugin_token_re(plugin, name):
    return re.compile(r"(?<![\w:-])" + re.escape(f"{plugin}:{name}") + r"(?![\w-])")


def skills_citing_plugin_file(
    repo_root: str, plugin: str, rel_in_plugin: str
) -> set[Key]:
    target = _plugin_file_target(repo_root, plugin, rel_in_plugin)
    return _skills_matching(
        repo_root,
        lambda text, *location: _text_cites_plugin_file(text, *location, target),
    )


def skills_for_workflow(repo_root: str, wf_plugin: str, wf_stem: str) -> set[Key]:
    token_re = _plugin_token_re(wf_plugin, wf_stem)
    target = _plugin_file_target(repo_root, wf_plugin, f"workflows/{wf_stem}.js")
    return _skills_matching(
        repo_root,
        lambda text, *location: (
            token_re.search(text) or _text_cites_plugin_file(text, *location, target)
        ),
    )


def skills_for_agent(repo_root: str, plugin: str, agent_name: str) -> set[Key]:
    token_re = _plugin_token_re(plugin, agent_name)
    matched = _skills_matching(repo_root, lambda text, *_: token_re.search(text))

    plugins_dir = Path(repo_root) / "plugins"
    if plugins_dir.is_dir():
        for wf_plugin_dir in sorted(plugins_dir.iterdir(), key=lambda p: p.name):
            wf_dir = wf_plugin_dir / "workflows"
            if not wf_dir.is_dir():
                continue
            for wf_path in sorted(wf_dir.iterdir(), key=lambda p: p.name):
                filename = wf_path.name
                if not filename.endswith(".js"):
                    continue
                if token_re.search(read_text_safe(str(wf_path))):
                    matched.update(
                        skills_for_workflow(
                            repo_root, wf_plugin_dir.name, filename[:-3]
                        )
                    )
    return matched


def is_script_path(parts: list[str]) -> bool:
    if "scripts" in parts[:-1]:
        return True
    ext = Path(parts[-1]).suffix.lower()
    return ext in SCRIPT_EXTENSIONS


def is_plugin_wide(rel_in_plugin: str) -> bool:
    if rel_in_plugin in PLUGIN_WIDE_FILES:
        return True
    parts = rel_in_plugin.split("/")
    if parts[0] in PLUGIN_WIDE_DIRS:
        return True
    return bool(
        parts[0].startswith("settings.")
        or (
            len(parts) == 2
            and parts[0] in (".claude", ".claude-plugin")
            and parts[1].startswith("settings.")
        )
    )


def skill_md_cut_groups(
    repo_root: str, diff_base: str, merge_base: str, rel_path: str
) -> CutGroups:
    base_text: str | None = git_show(repo_root, merge_base, rel_path)
    head_text: str | None = git_show(repo_root, "HEAD", rel_path)
    if base_text is None or head_text is None:
        return None
    base = cast("tuple[str, str]", split_frontmatter_loose(base_text))
    head = cast("tuple[str, str]", split_frontmatter_loose(head_text))
    base_fm = cast(Any, _parse_frontmatter_loose(base[0]))
    head_fm = cast(Any, _parse_frontmatter_loose(head[0]))
    other: Any = _classify_other_frontmatter(base_fm, head_fm)
    if other == "cut":
        return None
    if base[1] == head[1]:
        return []
    hunks = cast(Any, _skill_md_cut_hunks(repo_root, diff_base, rel_path, base_text))
    if hunks is None:
        return None
    groups: CutGroups = case_covers.cut_groups(base_text, head_text, hunks)
    return groups


def file_cut_groups(
    repo_root: str, diff_base: str, merge_base: str, rel_path: str
) -> CutGroups:
    if not rel_path.endswith(".md"):
        return None
    base_text: str | None = git_show(repo_root, merge_base, rel_path)
    head_text: str | None = git_show(repo_root, "HEAD", rel_path)
    if base_text is None or head_text is None:
        return None
    hunks = cast(Any, diff_cut_hunks(repo_root, diff_base, rel_path))
    if hunks is None:
        return None
    groups: CutGroups = case_covers.cut_groups(base_text, head_text, hunks)
    return groups


def is_test_script(filename: str) -> bool:
    lower = filename.lower()
    return ".test." in lower or (lower.startswith("test_") and lower.endswith(".py"))


def uncovered_cuts(
    plugin: str,
    skill: str,
    skill_cases: list[Any],
    cut_groups: dict[str, CutGroups],
) -> set[str]:
    found: set[str] = set()
    for path, groups in sorted(cut_groups.items()):
        cuts: list[tuple[str, frozenset[str] | None]] = (
            [(path, None)]
            if groups is None
            else [(f"{path}#{name}", reach) for name, reach in groups]
        )
        for label, reach in cuts:
            if not any(
                case.plugin != plugin
                or case_covers.covers_change(case.covers, skill, {path: reach})
                for case in skill_cases
            ):
                found.add(f"{plugin}:{skill}(covers:{label})")
    return found


def case_covers_skill(case: Any, skill_key: Key) -> bool:
    plugin, name = skill_key
    return skill_key in case.skills or any(
        rp == plugin and name.startswith(prefix) for rp, prefix in case.skill_prefixes
    )


def case_passes_flag(case: Any, flags: set[str]) -> bool:
    return any(
        re.search(r"(?<![\w-])" + re.escape(flag) + r"(?![\w-])", case.prompt)
        for flag in flags
    )


def case_covers_agent(case: Any, agent_key: Key) -> bool:
    plugin, name = agent_key
    return agent_key in case.agents or any(
        rp == plugin and name.startswith(prefix) for rp, prefix in case.agent_prefixes
    )


def agent_key_from_path(rel_path: str) -> Key | None:
    parts = rel_path.split("/")
    if (
        len(parts) == 4
        and parts[0] == "plugins"
        and parts[2] == "agents"
        and parts[3].endswith(".md")
    ):
        return parts[1], parts[3][:-3]
    return None


def note_agent_change(
    changed_agents: dict[Key, str], agent_key: Key, is_cut: bool
) -> None:
    if changed_agents.get(agent_key) != "cut":
        changed_agents[agent_key] = "cut" if is_cut else "additive"


class AgentRenameCandidates(NamedTuple):
    deleted: Sequence[Any]
    added: Sequence[Any]
    dispatchers: Sequence[str]


def pair_unmatched_agent_renames(
    repo_root: str,
    merge_base: str,
    candidates: AgentRenameCandidates,
    changed_agents: dict[Key, str],
) -> None:
    deleted_agents = candidates.deleted
    added_agents = candidates.added
    modified_dispatchers = candidates.dispatchers
    if not deleted_agents or not added_agents or not modified_dispatchers:
        return
    paired_old = set()
    for rel_path in modified_dispatchers:
        base_text = git_show(repo_root, merge_base, rel_path)
        head_text = git_show(repo_root, "HEAD", rel_path)
        if base_text is None or head_text is None:
            continue
        removed_here = [
            item
            for item in deleted_agents
            if item[0] not in paired_old
            and _plugin_token_re(*item[0]).search(base_text)
            and not _plugin_token_re(*item[0]).search(head_text)
        ]
        added_here = [
            item
            for item in added_agents
            if _plugin_token_re(*item[0]).search(head_text)
            and not _plugin_token_re(*item[0]).search(base_text)
        ]
        for old_key, old_path in removed_here:
            for new_key, new_path in added_here:
                note_agent_change(
                    changed_agents,
                    new_key,
                    diff_blobs_has_cut(repo_root, merge_base, old_path, new_path),
                )
                paired_old.add(old_key)
    for old_key in paired_old:
        changed_agents.pop(old_key, None)
