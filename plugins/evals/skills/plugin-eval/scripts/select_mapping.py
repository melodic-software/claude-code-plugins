"""Git helpers, diff classifiers, and file-to-skill/case mapping for select-cases.

Shared by `select-cases.py` to inspect `diff_base...HEAD`, classify markdown and
frontmatter edits, and resolve plugin files, workflows, agents, and suite
fixtures to the skills and eval cases that depend on them. Python 3.8+,
standard library only.
"""

from __future__ import annotations

import functools
import importlib.util
import json
import os
import re
import shutil
import subprocess
import sys
from collections.abc import Sequence
from pathlib import Path
from typing import TYPE_CHECKING, Any, NamedTuple, cast

MIN_PYTHON = (3, 8)

if TYPE_CHECKING:
    CutGroups = list[tuple[str, frozenset[str]]] | None

DESC_TOKEN_RE = re.compile(r"\w+|[^\w\s]")
YAML_TOP_KEY_RE = re.compile(r"^([A-Za-z_][A-Za-z0-9_.\-]*)[ \t]*:(?:[ \t]+(.*))?$")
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

GLOSSARY_PATHS = ("docs/glossary.md", "GLOSSARY.md")

HERE = Path(__file__).resolve().parent
VALIDATE_CASES_PY = str(
    HERE.parent.parent / "validate" / "scripts" / "validate-cases.py"
)


def _load_module(name, path):
    if name in sys.modules:
        return sys.modules[name]
    spec = importlib.util.spec_from_file_location(name, path)
    module = importlib.util.module_from_spec(spec)
    sys.modules[spec.name] = module
    spec.loader.exec_module(module)
    return module


validate_cases = _load_module("evals_validate_cases", VALIDATE_CASES_PY)
no_run_text = _load_module("evals_no_run_text", str(HERE / "no_run_text.py"))
suite_refs = _load_module("evals_suite_refs", str(HERE / "suite_refs.py"))
case_covers: Any = _load_module(
    "evals_case_covers",
    str(HERE.parents[2] / "scripts" / "case_covers.py"),
)
DIRNAME_INNER_RE = suite_refs.DIRNAME_INNER_RE
HIDDEN_SCRIPT_EXTS = suite_refs.HIDDEN_SCRIPT_EXTS
_parse_case_yaml_text = suite_refs._parse_case_yaml_text
_read_text_safe = suite_refs._read_text_safe
_extract_relative_paths = suite_refs._extract_relative_paths
_case_suite_files = suite_refs._case_suite_files
_norm_path = suite_refs._norm_path
cases_citing_suite_file = suite_refs.cases_citing_suite_file


def _git(repo_dir, *args):
    git = shutil.which("git") or "git"
    return subprocess.run(  # noqa: S603  # trusted git executable from PATH
        [git, "-C", repo_dir, "-c", "core.quotepath=false", *list(args)],
        capture_output=True,
        text=True,
        encoding="utf-8",
        errors="replace",
    )


def resolve_repo_root(repo_dir):
    """Return the git repository top-level directory, or None if unreadable."""
    done = _git(repo_dir, "rev-parse", "--show-toplevel")
    if done.returncode != 0:
        return None
    root = done.stdout.rstrip("\r\n")
    return str(Path(root).resolve()) if root else None


def resolve_merge_base(repo_root, diff_base):
    """Verify diff_base is readable and return the merge-base commit SHA."""
    verify = _git(
        repo_root, "rev-parse", "--verify", "--quiet", diff_base + "^{commit}"
    )
    if verify.returncode != 0:
        return None
    base = _git(repo_root, "merge-base", diff_base, "HEAD")
    if base.returncode != 0:
        return None
    sha = base.stdout.strip()
    return sha or None


def has_uncommitted_plugin_changes(repo_root):
    """True when `git status --porcelain` shows changes under `plugins/`, None on error."""
    done = _git(repo_root, "status", "--porcelain", "-z", "--", "plugins")
    if done.returncode != 0:
        return None
    return bool(done.stdout)


def changed_entries(repo_root, diff_base):
    """Return (status_code, path, new_path_or_none) entries for diff_base...HEAD."""
    done = _git(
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


def git_show(repo_root, rev, rel_path):
    """Return file text at rev:rel_path, or None if absent at that commit."""
    done = _git(repo_root, "show", f"{rev}:{rel_path}")
    if done.returncode != 0:
        return None
    return done.stdout


def line_flags(text):
    """Per line of `text`, the flags whose leading "With `--flag`, ..." clause conditions the
    paragraph or list item holding it; empty for a line no such clause conditions."""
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
    """0-based indexes of the unchanged lines just before and just after a `-U0` hunk side."""
    before = start - 2 if count else start - 1
    return before, before + count + 1


def _span_flags(lines, flags, first, count):
    """Flags conditioning every non-blank line in a hunk span, or None if any is unconditioned."""
    found = set()
    for index in range(first - 1, min(first - 1 + count, len(lines))):
        if not lines[index].strip():
            continue
        if not flags[index]:
            return None
        found.update(flags[index])
    return found


def _neighbor_flags(base, head, hunk):
    """Flags added when `hunk` alters the condition on an adjacent unchanged line, or None if unconditioned."""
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
    """The flags that condition every line `hunks` cut on both sides, or None when any non-blank
    cut line has no condition. An unchanged line next to a cut whose condition the cut changes
    (a deleted or rewritten flag clause leaving the rest of its paragraph) counts as cut too."""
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


class CutHunkOptions(NamedTuple):
    skip_old_lines_upto: int = 0
    skip_old_ranges: Sequence[tuple[int, int]] = ()
    allow_heading_renames: bool = False
    pairs: Sequence[tuple[str, str]] = ()
    comment_style: str | None = None


_DEFAULT_CUT_HUNK_OPTIONS = CutHunkOptions()


def _hunk_words_cut(old, new_lines):
    """Old words must survive in order; a flip word inserted into a line that keeps old words
    is a cut, while a wholly new line stays additive."""
    index = 0
    for words in new_lines:
        added = []
        kept_here = False
        for word in words:
            if index < len(old) and word == old[index]:
                index += 1
                kept_here = True
            else:
                added.append(word)
        if kept_here and any(no_run_text.flips_meaning(word) for word in added):
            return True
    return index != len(old)


def _cut_hunks(diff_text, options: CutHunkOptions = _DEFAULT_CUT_HUNK_OPTIONS):
    """`(old_start, old_count, new_start, new_count)` of each cut hunk, or None for a binary diff.

    A hunk that edits an existing line is a cut unless every old word survives, in order, in
    its new lines and no inserted word flips their meaning: a re-wrap or a pure insertion. A hunk
    whose old lines all sit inside one of `options.skip_old_ranges` (inclusive line pairs) is not a
    cut, nor one that only swaps glossary-decided terms (`options.pairs`) or only deletes whole
    comment lines (`options.comment_style`), nor, with `options.allow_heading_renames`, one that
    only renames routing headings."""
    hunks = []
    for line in diff_text.splitlines():
        if line.startswith("Binary files "):
            return None
        match = no_run_text.HUNK_HEADER_RE.match(line)
        if match:
            old_start = int(match.group(1))
            old_count = 1 if match.group(2) is None else int(match.group(2))
            old_end = old_start + old_count - 1
            skipped = any(
                lo <= old_start and old_end <= hi for lo, hi in options.skip_old_ranges
            )
            keep = (
                old_count > 0 and old_end > options.skip_old_lines_upto and not skipped
            )
            new_count = 1 if match.group(4) is None else int(match.group(4))
            span = (old_start, old_count, int(match.group(3)), new_count)
            hunks.append([keep, [], [], [], [], old_start, span])
        elif hunks and line.startswith("-") and not line.startswith("---"):
            hunks[-1][1].extend(line[1:].split())
            hunks[-1][3].append(line[1:])
        elif hunks and line.startswith("+") and not line.startswith("+++"):
            hunks[-1][2].append(line[1:].split())
            hunks[-1][4].append(line[1:])
    for hunk in hunks:
        if hunk[0] and (
            (
                options.allow_heading_renames
                and no_run_text._is_routing_heading_rename(hunk[3], hunk[4])
            )
            or no_run_text._hunk_is_no_run(
                hunk[3], hunk[4], options.pairs, options.comment_style, hunk[5]
            )
        ):
            hunk[0] = False

    return [hunk[6] for hunk in hunks if hunk[0] and _hunk_words_cut(hunk[1], hunk[2])]


def _diff_has_cut_hunks(diff_text, options: CutHunkOptions = _DEFAULT_CUT_HUNK_OPTIONS):
    cuts = _cut_hunks(diff_text, options)
    return cuts is None or bool(cuts)


def diff_cut_hunks(
    repo_root,
    diff_base,
    rel_path,
    options: CutHunkOptions = _DEFAULT_CUT_HUNK_OPTIONS,
):
    """The `-U0` hunks that modify or remove an existing line past the skipped prefix and outside
    the skipped ranges, as `_cut_hunks` returns them; None when git fails or the diff is binary."""
    done = _git(
        repo_root,
        "diff",
        "-U0",
        "--no-renames",
        diff_base + "...HEAD",
        "--",
        rel_path,
    )
    if done.returncode != 0:
        return None
    merge_base = resolve_merge_base(repo_root, diff_base)
    base = git_show(repo_root, merge_base, rel_path) or ""
    return _cut_hunks(
        done.stdout,
        options._replace(
            pairs=decided_term_pairs(repo_root, merge_base),
            comment_style=no_run_text.comment_style(rel_path, base),
        ),
    )


def diff_has_cut(repo_root, diff_base, rel_path):
    """True when any `-U0` hunk modifies or removes an existing line."""
    cuts = diff_cut_hunks(repo_root, diff_base, rel_path)
    return cuts is None or bool(cuts)


def diff_blobs_has_cut(repo_root, merge_base, old_path, new_path):
    """True when `-U0` diff between `merge_base:old_path` and `HEAD:new_path` removes/edits a line."""
    done = _git(
        repo_root,
        "diff",
        "-U0",
        f"{merge_base}:{old_path}",
        f"HEAD:{new_path}",
    )
    if done.returncode != 0:
        return True
    base = git_show(repo_root, merge_base, old_path) or ""
    return _diff_has_cut_hunks(
        done.stdout,
        CutHunkOptions(
            pairs=decided_term_pairs(repo_root, merge_base),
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


def _split_frontmatter_loose(text):
    try:
        return validate_cases.split_markdown(text)
    except validate_cases.ParseError:
        lines = text.splitlines()
        if not lines or lines[0].strip() != "---":
            return None, text
        for index in range(1, len(lines)):
            if lines[index].strip() == "---":
                return "\n".join(lines[1:index]), "\n".join(lines[index + 1 :])
        return None, text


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
        match = YAML_TOP_KEY_RE.match(raw)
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


@functools.lru_cache(maxsize=None)  # noqa: UP033  # Python 3.8 minimum (MIN_PYTHON)
def decided_term_pairs(repo_root, rev):
    """The glossary's rejected-to-decided term pairs at `rev`, empty when no glossary exists."""
    for path in GLOSSARY_PATHS:
        text = git_show(repo_root, rev, path)
        if text is not None:
            return no_run_text._parse_rejected_terms(text)
    return ()


def swap_rename_pairs(repo_root, merge_base, deleted, added):
    """(deleted, added) path pairs git did not pair as a rename whose path and content differ only
    by decided-term swaps."""
    pairs = []
    unused = list(added)
    for old_path in deleted:
        for new_path in unused:
            if is_no_run_file_change(repo_root, merge_base, old_path, new_path):
                pairs.append((old_path, new_path))
                unused.remove(new_path)
                break
    return pairs


def is_no_run_file_change(repo_root, merge_base, old_path, new_path, hidden=False):
    """True when `old_path` at merge_base and `new_path` at HEAD differ only by decided-term swaps
    (path and content) and whole-comment-line deletions; under `evals/`, comment deletions count
    only when `hidden`."""
    pairs = decided_term_pairs(repo_root, merge_base)
    if Path(new_path).suffix.lower() in SCRIPT_EXTENSIONS:
        pairs = ()
    old_id, new_id = old_path.split("/")[:4], new_path.split("/")[:4]
    if old_id != new_id and old_id[2:3] in (["skills"], ["agents"], ["commands"]):
        return False
    if old_path != new_path and not no_run_text.is_term_swap_only(
        old_path, new_path, pairs
    ):
        return False
    done = _git(
        repo_root, "diff", "-U0", f"{merge_base}:{old_path}", f"HEAD:{new_path}"
    )
    if done.returncode != 0:
        return False
    hunks = no_run_text._raw_hunks(done.stdout)
    style = no_run_text.comment_style(
        new_path,
        git_show(repo_root, merge_base, old_path) or "",
        hidden,
        _parse_case_yaml_text,
    )
    return bool(hunks) and all(
        no_run_text._hunk_is_no_run(old, new, pairs, style, start)
        for start, old, new in hunks
    )


def _value_text(value):
    return value if isinstance(value, str) else json.dumps(value, sort_keys=True)


def _classify_description_change(base_fm, head_fm, pairs=(), plugins=frozenset()):
    """`cut`, `additive`, `exempt` (routing clauses, skill tokens or decided terms only) or
    None; a cut in either key wins, then an additive edit."""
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
            str(old_val), str(new_val), pairs, plugins
        ):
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


def _classify_other_frontmatter(base_fm, head_fm, pairs=()):
    """An added key, or a non-`name` value changed only by decided-term swaps, is additive."""
    base_other = {k: v for k, v in base_fm.items() if k not in DESCRIPTION_KEYS}
    head_other = {k: v for k, v in head_fm.items() if k not in DESCRIPTION_KEYS}
    if base_other == head_other:
        return None
    for key, old_val in base_other.items():
        new_val = head_other.get(key)
        if new_val != old_val and (
            new_val is None
            or key == "name"
            or not no_run_text.is_term_swap_only(
                _value_text(old_val), _value_text(new_val), pairs
            )
        ):
            return "cut"
    return "additive"


def classify_skill_md(repo_root, diff_base, merge_base, rel_path):
    """Return (body_class, desc_class, cut_flags) for a changed SKILL.md; `cut_flags` names the
    flags that condition every cut line when the body cut is the only cut, else None."""
    base_text = git_show(repo_root, merge_base, rel_path)
    head_text = git_show(repo_root, "HEAD", rel_path)
    if head_text is None:
        base_fm = _parse_frontmatter_loose(_split_frontmatter_loose(base_text or "")[0])
        desc = "cut" if any(k in base_fm for k in DESCRIPTION_KEYS) else None
        return "cut", desc, None
    if base_text is None:
        head_fm = _parse_frontmatter_loose(_split_frontmatter_loose(head_text)[0])
        desc = "additive" if any(k in head_fm for k in DESCRIPTION_KEYS) else None
        return "additive", desc, None

    base_fm_raw, base_body = _split_frontmatter_loose(base_text)
    head_fm_raw, head_body = _split_frontmatter_loose(head_text)
    base_fm = _parse_frontmatter_loose(base_fm_raw)
    head_fm = _parse_frontmatter_loose(head_fm_raw)

    pairs = decided_term_pairs(repo_root, merge_base)
    plugin_dir = Path(repo_root) / "plugins"
    plugins = (
        frozenset(p.name for p in plugin_dir.iterdir())
        if plugin_dir.is_dir()
        else frozenset()
    )
    desc_class = _classify_description_change(base_fm, head_fm, pairs, plugins)
    other_fm_class = _classify_other_frontmatter(base_fm, head_fm, pairs)

    body_class = None
    cut_flags = None
    if base_body != head_body:
        cuts = diff_cut_hunks(
            repo_root,
            diff_base,
            rel_path,
            CutHunkOptions(
                skip_old_lines_upto=_frontmatter_end_line(base_text),
                skip_old_ranges=no_run_text._no_run_section_lines(base_text),
                allow_heading_renames=True,
            ),
        )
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
    """Every YAML comment in `text`: each whole comment line, and each comment after a value that
    starts outside a quoted scalar; every line holding a `#` when a quoted scalar spans lines."""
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


def is_description_only_case_edit(repo_root, merge_base, rel_path, filename):
    """True when a modified case.yaml or prompt.md changes only its description."""
    base_text = git_show(repo_root, merge_base, rel_path)
    head_text = git_show(repo_root, "HEAD", rel_path)
    if base_text is None or head_text is None:
        return False
    try:
        if filename == "case.yaml":
            base_doc = _parse_case_yaml_text(base_text)
            head_doc = _parse_case_yaml_text(head_text)
            if not isinstance(base_doc, dict) or not isinstance(head_doc, dict):
                return False
            base_rest = {k: v for k, v in base_doc.items() if k != "description"}
            head_rest = {k: v for k, v in head_doc.items() if k != "description"}
            return base_rest == head_rest and _comment_lines(
                base_text
            ) == _comment_lines(head_text)
        if filename == "prompt.md":
            base_fm_raw, base_body = validate_cases.split_markdown(base_text)
            head_fm_raw, head_body = validate_cases.split_markdown(head_text)
            if base_body != head_body or base_fm_raw is None or head_fm_raw is None:
                return False
            base_fm = validate_cases.parse_yaml(base_fm_raw)
            head_fm = validate_cases.parse_yaml(head_fm_raw)
            base_rest = {k: v for k, v in base_fm.items() if k != "description"}
            head_rest = {k: v for k, v in head_fm.items() if k != "description"}
            return base_rest == head_rest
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


def _text_cites_plugin_file(text, fpath, p_name, skill_dir, target: _PluginFileTarget):
    plugin_root_re, repo_path_re, bare_re = target.patterns
    if repo_path_re.search(text):
        return True
    if p_name == target.plugin and plugin_root_re.search(text):
        return True
    base_dir = Path(fpath).parent
    for token in _extract_relative_paths(text):
        if _norm_path(str(base_dir / token)) == target.target_abs:
            return True
    if p_name == target.plugin and bare_re.search(text):
        local_shadow = Path(skill_dir).joinpath(*target.rel_in_plugin.split("/"))
        if not local_shadow.exists():
            return True
    return False


def skills_citing_plugin_file(repo_root, plugin, rel_in_plugin):
    """Skills across all plugins whose files cite `plugins/<plugin>/<rel_in_plugin>`."""
    target = _PluginFileTarget(
        plugin=plugin,
        rel_in_plugin=rel_in_plugin,
        target_abs=_norm_path(
            str(Path(repo_root) / "plugins" / plugin / rel_in_plugin)
        ),
        patterns=_build_file_citation_patterns(plugin, rel_in_plugin),
    )
    matched = set()
    for p_name, skill, skill_dir, fpath in _iter_skill_files(repo_root):
        if (p_name, skill) in matched:
            continue
        text = _read_text_safe(fpath)
        if not text:
            continue
        if _text_cites_plugin_file(text, fpath, p_name, skill_dir, target):
            matched.add((p_name, skill))
    return matched


def skills_for_workflow(repo_root, wf_plugin, wf_stem):
    """Skills across all plugins naming `<wf_plugin>:<wf_stem>` or citing its script."""
    token_re = re.compile(
        r"(?<![\w:-])" + re.escape(f"{wf_plugin}:{wf_stem}") + r"(?![\w-])"
    )
    rel_in_plugin = f"workflows/{wf_stem}.js"
    target = _PluginFileTarget(
        plugin=wf_plugin,
        rel_in_plugin=rel_in_plugin,
        target_abs=_norm_path(
            str(
                Path(repo_root)
                / "plugins"
                / wf_plugin
                / "workflows"
                / (wf_stem + ".js")
            )
        ),
        patterns=_build_file_citation_patterns(wf_plugin, rel_in_plugin),
    )
    matched = set()
    for p_name, skill, skill_dir, fpath in _iter_skill_files(repo_root):
        if (p_name, skill) in matched:
            continue
        text = _read_text_safe(fpath)
        if not text:
            continue
        if token_re.search(text) or _text_cites_plugin_file(
            text, fpath, p_name, skill_dir, target
        ):
            matched.add((p_name, skill))
    return matched


def skills_for_agent(repo_root, plugin, agent_name):
    """Skills referencing `plugin:agent` directly or through `workflows/*.js`."""
    token_re = re.compile(
        r"(?<![\w:-])" + re.escape(f"{plugin}:{agent_name}") + r"(?![\w-])"
    )
    matched = set()
    for p_name, skill, _, fpath in _iter_skill_files(repo_root):
        if (p_name, skill) in matched:
            continue
        if token_re.search(_read_text_safe(fpath)):
            matched.add((p_name, skill))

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
                if token_re.search(_read_text_safe(str(wf_path))):
                    matched.update(
                        skills_for_workflow(
                            repo_root, wf_plugin_dir.name, filename[:-3]
                        )
                    )
    return matched


def _is_script_path(parts):
    if "scripts" in parts[:-1]:
        return True
    ext = Path(parts[-1]).suffix.lower()
    return ext in SCRIPT_EXTENSIONS


def _is_plugin_wide(rel_in_plugin):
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
    """The sections of a SKILL.md that its body cut touches, as `case_covers.cut_groups`
    returns them; None (the whole file) when it is added or deleted, a frontmatter key other
    than the description is cut, or git cannot diff it."""
    base_text: str | None = git_show(repo_root, merge_base, rel_path)
    head_text: str | None = git_show(repo_root, "HEAD", rel_path)
    if base_text is None or head_text is None:
        return None
    base = cast("tuple[str, str]", _split_frontmatter_loose(base_text))
    head = cast("tuple[str, str]", _split_frontmatter_loose(head_text))
    base_fm = cast(Any, _parse_frontmatter_loose(base[0]))
    head_fm = cast(Any, _parse_frontmatter_loose(head[0]))
    pairs: Any = decided_term_pairs(repo_root, merge_base)
    other: Any = _classify_other_frontmatter(base_fm, head_fm, pairs)
    if other == "cut":
        return None
    if base[1] == head[1]:
        return []
    skip_upto: Any = _frontmatter_end_line(base_text)
    skip_ranges: Any = no_run_text._no_run_section_lines(base_text)
    hunks = cast(
        Any,
        diff_cut_hunks(
            repo_root,
            diff_base,
            rel_path,
            CutHunkOptions(
                skip_old_lines_upto=skip_upto,
                skip_old_ranges=skip_ranges,
                allow_heading_renames=True,
            ),
        ),
    )
    if hunks is None:
        return None
    groups: CutGroups = case_covers.cut_groups(base_text, head_text, hunks)
    return groups


def file_cut_groups(
    repo_root: str, diff_base: str, merge_base: str, rel_path: str
) -> CutGroups:
    """The sections of a Markdown skill file that its cut touches, as
    `case_covers.cut_groups` returns them; None (the whole file) for
    any other file, an added or deleted one, or one git cannot diff."""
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


def _is_test_script(filename):
    lower = filename.lower()
    return ".test." in lower or (lower.startswith("test_") and lower.endswith(".py"))


def uncovered_cuts(
    plugin: str,
    skill: str,
    skill_cases: list[Any],
    cut_groups: dict[str, CutGroups],
) -> set[str]:
    """`<plugin>:<skill>(covers:<path>[#<section>])` for each cut section of `skill`
    no case covers; a whole-file cut is named by its path."""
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


def _case_covers_skill(case, skill_key):
    plugin, name = skill_key
    return skill_key in case.skills or any(
        rp == plugin and name.startswith(prefix) for rp, prefix in case.skill_prefixes
    )


def case_passes_flag(case, flags):
    """True when the case prompt passes any of `flags`, alone or as `--flag=value`."""
    return any(
        re.search(r"(?<![\w-])" + re.escape(flag) + r"(?![\w-])", case.prompt)
        for flag in flags
    )


def _case_covers_agent(case, agent_key):
    plugin, name = agent_key
    return agent_key in case.agents or any(
        rp == plugin and name.startswith(prefix) for rp, prefix in case.agent_prefixes
    )


def _agent_key_from_path(rel_path):
    parts = rel_path.split("/")
    if (
        len(parts) == 4
        and parts[0] == "plugins"
        and parts[2] == "agents"
        and parts[3].endswith(".md")
    ):
        return parts[1], parts[3][:-3]
    return None


def _agent_token_re(plugin, agent_name):
    return re.compile(
        r"(?<![\w:-])" + re.escape(f"{plugin}:{agent_name}") + r"(?![\w-])"
    )


class AgentRenameCandidates(NamedTuple):
    deleted: Sequence[Any]
    added: Sequence[Any]
    dispatchers: Sequence[str]


def _pair_unmatched_agent_renames(
    repo_root,
    merge_base,
    candidates: AgentRenameCandidates,
    changed_agents,
):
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
            and _agent_token_re(*item[0]).search(base_text)
            and not _agent_token_re(*item[0]).search(head_text)
        ]
        added_here = [
            item
            for item in added_agents
            if _agent_token_re(*item[0]).search(head_text)
            and not _agent_token_re(*item[0]).search(base_text)
        ]
        for old_key, old_path in removed_here:
            for new_key, new_path in added_here:
                kind = (
                    "cut"
                    if diff_blobs_has_cut(repo_root, merge_base, old_path, new_path)
                    else "additive"
                )
                if changed_agents.get(new_key) != "cut":
                    changed_agents[new_key] = kind
                paired_old.add(old_key)
    for old_key in paired_old:
        changed_agents.pop(old_key, None)
