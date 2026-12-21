"""Which eval-suite files a case file names, copies or runs, for select-cases' mapping and its
agent-visibility check. Python 3.8+, standard library only.
"""

from __future__ import annotations

import collections
import importlib.util
import os
import re
import sys
from pathlib import Path


def norm_path(raw: str) -> str:
    p = Path(raw)
    parts: list[str] = []
    for part in p.parts:
        if part in ("", "."):
            continue
        if part == ".." and parts and parts[-1] != "..":
            if parts[-1] != p.anchor:
                parts.pop()
        else:
            parts.append(part)
    return str(Path(*parts)) if parts else "."


_norm_path = norm_path


DELIM_REL_PATH_RES = (
    re.compile(r"<((?:\.\.?/)+[^<>#\r\n]+)(?:#[^<>\r\n]*)?>"),
    re.compile(r'"((?:\.\.?/)+[^"#\r\n]+)(?:#[^"\r\n]*)?"'),
    re.compile(r"'((?:\.\.?/)+[^'#\r\n]+)(?:#[^'\r\n]*)?'"),
    re.compile(r"`((?:\.\.?/)+[^`#\r\n]+)(?:#[^`\r\n]*)?`"),
)
UNQUOTED_REL_PATH_RE = re.compile(r"(?:\.\.?/)+[^\s)\]`\"'>#;]+")
SHELL_ASSIGN_RE = re.compile(
    r"^[ \t]*(?:(?:local|readonly|export)[ \t]+)?([A-Za-z_][A-Za-z0-9_]*)=(.+)$"
)
DIRNAME_INNER_RE = re.compile(
    r"""\$\(\s*dirname\s+["']?(?:\$\{?BASH_SOURCE(?:\[0\])?\}?|\$0)["']?\s*\)"""
)
PWD_TAIL_RE = re.compile(r"""["']?\s*&&\s*pwd(?:\s+-[PL])?\s*\)""")
HIDDEN_SCRIPT_EXTS = frozenset([".sh", ".bash"])
CD_PWD_RE = re.compile(
    r"""^["']?\$\(\s*cd\s+["']?(?P<arg>[^"'\s)]+)["']?\s*&&\s*pwd(?:\s+-[PL])?\s*\)"""
    r"""(?P<after>[^"'\s]*)["']?$"""
)
COMMAND_START = (
    r"(?:^|[;&|({`)]|\$\(|<\(|>\(|!|\b(?:if|elif|then|do|else|while|until|coproc)\b"
    r"|\b(?:exec|command|builtin|time|nohup|env|sudo|doas|su|xargs|nice|timeout|stdbuf|setsid"
    r"|ionice|chroot|strace|busybox|chrt|taskset|unbuffer)\b"
    r"""(?:\s+(?:-\S+(?:\s+[^\s-]\S*)?|\d\S*|'[^']*'|[A-Za-z_]\w*=\S*))*"""
    r"""|(?:^|\s)[A-Za-z_]\w*\+?=(?:"[^"]*"|'[^']*'|[^\s"'])*\s)\s*"""
)
RUNS_STRING_RE = re.compile(
    COMMAND_START + r"(?:eval|trap|alias)(?=\s|$)"
    r"|" + COMMAND_START + r"(?:source|\.)\s+(?:/dev/|<\(|-(?:\s|$)|[^\n]*<<)"
    r"|\|\s*(?:bash|zsh|sh)\b|\b(?:bash|zsh|sh)\s+(?:-[A-Za-z]+\s+)*-[A-Za-z]*c\b"
)
CD_WORD_RE = re.compile(COMMAND_START + r"(?:cd|pushd|popd)\b")
PLUGINS_FIELD_RE = re.compile(
    r"""^plugins:\s*\[\s*["'][^"']+["']\s*(?:,\s*["'][^"']+["']\s*)*\]\s*$"""
)
SCRIPT_RUN_RE = re.compile(
    r"""^(?:\(\s*cd\s+(?P<cd>"[^"]*"|'[^']*'|[^\s;&|]+)\s*&&\s*)?"""
    r"""(?:(?:exec|command|then|do|else|!)\s+)*(?:(?:bash|sh|source|\.)\s+(?:-(?!c\b)[A-Za-z]+\s+)*)?"""
    r"""(?P<path>"(?:\$\([^)]*\)|[^"$]|\$(?!\())*"|'[^']*'|(?:\$\([^)]*\)|\$\{[^}]*\}|[^\s;&|<>"'(){}$]|\$(?![({]))+)"""
    r"""(?P<rest>(?:\s.*)?)$"""
)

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


def _parse_case_yaml_text(text):
    stripped = text.lstrip()
    if stripped.startswith("---"):
        stripped = stripped[3:]
    return validate_cases.parse_yaml(stripped)


def _read_text_safe(path):
    try:
        with Path(path).open("r", encoding="utf-8", errors="ignore") as handle:
            return handle.read()
    except OSError:
        return ""


def _extract_relative_paths(text):
    paths = []
    seen = set()
    for pat in DELIM_REL_PATH_RES:
        for match in pat.finditer(text):
            token = match.group(1)
            if token not in seen:
                seen.add(token)
                paths.append(token)
    for token in UNQUOTED_REL_PATH_RE.findall(text):
        for candidate in (token, token.rstrip(".,:")):
            if candidate and candidate not in seen:
                seen.add(candidate)
                paths.append(candidate)
    return paths


def _suffix_after(text, start, end):
    quote = text[start - 1] if start > 0 and text[start - 1] in ('"', "'") else None
    if quote and text[end : end + 2] == quote + "/":
        end, quote = end + 1, None
    if end >= len(text) or text[end] != "/":
        return ""
    stop_chars = (quote, "\r", "\n") if quote else tuple(" \t\r\n\"'`)&|;<>#")
    pos = end
    while pos < len(text) and text[pos] not in stop_chars:
        pos += 1
    return text[end:pos]


def _resolve_shell_subpath(base_dir, suffix):
    if not suffix:
        return _norm_path(base_dir)
    parts = [seg for seg in suffix.split("/") if seg]
    static = []
    for seg in parts:
        if "$" in seg:
            break
        static.append(seg)
    if not static:
        return _norm_path(base_dir)
    return _norm_path(str(Path(base_dir).joinpath(*static)))


def _dirname_resolved(text, dn_match, base_dir):
    suffix = _suffix_after(text, dn_match.start(), dn_match.end())
    resolved = _resolve_shell_subpath(base_dir, suffix)
    tail_pos = dn_match.end() + len(suffix)
    pwd_tail = PWD_TAIL_RE.match(text, tail_pos)
    if pwd_tail:
        outer_start = text.rfind("$(", 0, dn_match.start())
        outer_suffix = _suffix_after(
            text, outer_start if outer_start >= 0 else 0, pwd_tail.end()
        )
        if outer_suffix:
            resolved = _resolve_shell_subpath(resolved, outer_suffix)
    return resolved


def _in_eval_suite(path, eval_norm):
    return path != eval_norm and path.startswith(eval_norm + os.sep)


def _top_level_text(text):
    """`text` with every quoted run, `$(...)` and `${...}` cut, or None when it does not read
    cleanly (a backtick, an unbalanced bracket or an open quote)."""
    out, index, quote = [], 0, None
    while index < len(text):
        char = text[index]
        if char == "\\" and quote != "'":
            index += 2
            continue
        if quote == "'":
            quote = None if char == "'" else quote
        elif text.startswith(("$(", "${"), index):
            opener = text[index + 1]
            close = _match_close(text, index + 2, opener, ")" if opener == "(" else "}")
            if close is None:
                return None
            index = close + 1
            continue
        elif quote == '"':
            quote = None if char == '"' else quote
        elif char == "`":
            return None
        elif char in "'\"":
            quote = char
        else:
            out.append(char)
        index += 1
    return None if quote else "".join(out)


def _is_lone_assignment(line):
    """`line` (its trailing comment cut) only assigns one word: nothing runs after or with it."""
    start = no_run_text.shell_comment_start(line)
    rhs = (
        SHELL_ASSIGN_RE.match(line[:start] if start is not None else line)
        .group(2)
        .strip()
    )
    top = _top_level_text(rhs)
    return top is not None and not re.search(r"[\s;&|<>()]", top)


def _shell_var_dirs(lines, base_dir):
    """{variable: the path it holds} for assignments `_line_refs` can resolve, and the 0-based
    numbers of the lines that do nothing but such an assignment."""
    var_dirs = {}
    assign_lines = set()
    for line_no, line in enumerate(lines):
        stripped = line.lstrip()
        if not stripped or stripped.startswith("#"):
            continue
        assign = SHELL_ASSIGN_RE.match(line)
        if not assign:
            continue
        var_name, rhs = assign.group(1), assign.group(2).strip()
        if not _is_lone_assignment(line):
            line_no = None
        dn_match = DIRNAME_INNER_RE.search(rhs)
        if dn_match:
            var_dirs[var_name] = _dirname_resolved(rhs, dn_match, base_dir)
            assign_lines.add(line_no)
            continue
        cd_pwd = CD_PWD_RE.match(rhs)
        if cd_pwd:
            arg = cd_pwd.group("arg")
            for known_var, known_dir in list(var_dirs.items()):
                use = re.match(
                    r"\$\{?" + re.escape(known_var) + r"\}?(?![A-Za-z0-9_])", arg
                )
                if use:
                    resolved = _resolve_shell_subpath(known_dir, arg[use.end() :])
                    var_dirs[var_name] = _resolve_shell_subpath(
                        resolved, cd_pwd.group("after")
                    )
                    assign_lines.add(line_no)
                    break
            continue
        for known_var, known_dir in list(var_dirs.items()):
            var_use = re.match(
                r"""^["']?(?:\$\{"""
                + re.escape(known_var)
                + r"""\}|\$"""
                + re.escape(known_var)
                + r"""(?![A-Za-z0-9_]))""",
                rhs,
            )
            if var_use:
                start_offset = 1 if rhs[0] in ('"', "'") else 0
                suffix = _suffix_after(rhs, start_offset, var_use.end())
                var_dirs[var_name] = _resolve_shell_subpath(known_dir, suffix)
                assign_lines.add(line_no)
                break
    assign_lines.discard(None)
    return var_dirs, assign_lines


def _holds_suite(path, eval_norm):
    return path == eval_norm or eval_norm.startswith(path + os.sep)


def _match_close(line, index, opener, closer):
    """Index of the `closer` that balances an `opener` already open before `index`, skipping
    quoted text; None when the line ends first."""
    depth, quote = 1, None
    while index < len(line):
        char = line[index]
        if char == "\\" and quote != "'":
            index += 2
            continue
        if quote:
            quote = None if char == quote else quote
        elif char in "'\"":
            quote = char
        elif char in (opener, closer):
            depth += 1 if char == opener else -1
            if not depth:
                return index
        index += 1
    return None


def _line_refs(line, base_dir, var_dirs, eval_norm, wide=None):
    """The suite paths `line` names; one naming the suite folder or a folder above it goes into
    `wide` when given."""
    refs = set()

    def keep(resolved):
        if _in_eval_suite(resolved, eval_norm):
            refs.add(resolved)
        elif wide is not None and _holds_suite(resolved, eval_norm):
            wide.add(resolved)

    for dn_match in DIRNAME_INNER_RE.finditer(line):
        keep(_dirname_resolved(line, dn_match, base_dir))
    for token in _extract_relative_paths(line):
        keep(_norm_path(str(Path(base_dir) / token)))
    for var_name, var_dir in var_dirs.items():
        var_re = re.compile(
            r"\$\{"
            + re.escape(var_name)
            + r"\}|\$"
            + re.escape(var_name)
            + r"(?![A-Za-z0-9_])"
        )
        for match in var_re.finditer(line):
            suffix = _suffix_after(line, match.start(), match.end())
            keep(_resolve_shell_subpath(var_dir, suffix))
    return refs


def runs_strings(lines, inside):
    """Some code line outside the heredoc and string lines `inside` (1-based) pipes into a shell,
    runs a string (`eval`, `bash -c`, `trap`, `alias`) or sources a stream (`/dev/stdin`, `<(...)`, a here-string), so
    text this reading takes as literal may run."""
    return any(
        number not in inside
        and not line.lstrip().startswith("#")
        and RUNS_STRING_RE.search(line)
        for number, line in enumerate(lines, 1)
    )


def _plain_cd_run(shape, base_dir, var_dirs, eval_norm):
    """A run line with no `(cd <dir> && ` prefix, or one whose `<dir>` names nothing in or above
    the suite and after whose script nothing else runs, so no argument is read relative to a
    suite folder."""
    if shape.group("cd") is None:
        return True
    wide = set()
    if _line_refs(shape.group("cd"), base_dir, var_dirs, eval_norm, wide) or wide:
        return False
    rest = shape.group("rest").rstrip()
    top = _top_level_text(rest[:-1] if rest.endswith(")") else rest)
    return top is not None and not re.search(r"[;&|()]", top)


def _case_yaml_context_sites(
    text: str, base_dir: str, eval_norm: str
) -> list[tuple[str | None, set[str], str | None, str, set[str], bool]]:
    try:
        doc = _parse_case_yaml_text(text)
    except validate_cases.ParseError:
        return []
    context = doc.get("context") if isinstance(doc, dict) else None
    if not isinstance(context, dict):
        return []
    sites: list[tuple[str | None, set[str], str | None, str, set[str], bool]] = []
    for field in ("scaffold_script", "history_file", "add_dirs"):
        value = context.get(field)
        entries = value if isinstance(value, list) else [value]
        for entry in entries:
            if isinstance(entry, str) and entry:
                resolved = _norm_path(str(Path(base_dir) / entry))
                if _in_eval_suite(resolved, eval_norm):
                    runs = resolved if field == "scaffold_script" else None
                    sites.append((None, {resolved}, runs, "", set(), False))
                elif _holds_suite(resolved, eval_norm):
                    sites.append((None, set(), None, "", set(), True))
    return sites


def _apply_own_plugin_refs(
    line: str, base_dir: str, eval_norm: str, refs: set[str], wide: set[str]
) -> set[str]:
    entries = [
        _norm_path(str(Path(base_dir) / entry))
        for entry in re.findall(r"""["']([^"']+)["']""", line)
    ]
    if all(
        e == str(Path(eval_norm).parent) or not _holds_suite(e, eval_norm)
        for e in entries
    ):
        wide = set()
    refs.update(e for e in entries if _in_eval_suite(e, eval_norm))
    return wide


def _shell_run_parts(
    stripped: str, base_dir: str, var_dirs: dict[str, str], eval_norm: str
) -> tuple[str, str, set[str]] | None:
    shape = SCRIPT_RUN_RE.match(stripped)
    if not shape:
        return None
    path_refs = _line_refs(shape.group("path"), base_dir, var_dirs, eval_norm)
    if len(path_refs) == 1 and _plain_cd_run(shape, base_dir, var_dirs, eval_norm):
        rest = shape.group("rest")
        return (
            next(iter(path_refs)),
            rest,
            _line_refs(rest, base_dir, var_dirs, eval_norm),
        )
    return None


def _suite_ref_sites(fpath, text, eval_norm, visibility=False):
    """Each reference `fpath` makes into the suite: (line, refs, runs, rest, rest_refs, wide),
    where `runs` is the one script a shell line or a `scaffold_script` value executes, `rest` the
    line after that script's path, and `wide` whether it names the suite folder or one above. With
    `visibility`, a top-level `plugins: [...]` line of a `case.yaml` or
    `prompt.md` naming the plugin the suite belongs to, which is the plugin loaded by default, is skipped."""
    fpath_obj = Path(fpath)
    base_dir = str(fpath_obj.parent)
    lines = text.splitlines()
    var_dirs, assign_lines = _shell_var_dirs(lines, base_dir)
    is_shell = fpath_obj.suffix.lower() in HIDDEN_SCRIPT_EXTS
    own_plugin = fpath_obj.name in ("case.yaml", "prompt.md") and visibility
    sites = []
    for line_no, line in enumerate(lines):
        if line_no in assign_lines:
            continue
        stripped = line.lstrip()
        if not stripped or stripped.startswith("#"):
            continue
        wide = set()
        refs = _line_refs(line, base_dir, var_dirs, eval_norm, wide)
        if own_plugin and PLUGINS_FIELD_RE.match(line):
            wide = _apply_own_plugin_refs(line, base_dir, eval_norm, refs, wide)
        if not refs and not wide:
            continue
        runs, rest, rest_refs = None, line, refs
        if is_shell:
            run_parts = _shell_run_parts(stripped, base_dir, var_dirs, eval_norm)
            if run_parts is not None:
                runs, rest, rest_refs = run_parts
            elif visibility and runs is None:
                top = _top_level_text(stripped)
                if CD_WORD_RE.search(stripped if top is None else top):
                    wide = wide or refs
        sites.append((line, refs, runs, rest, rest_refs, bool(wide)))

    if fpath_obj.name == "case.yaml":
        sites.extend(_case_yaml_context_sites(text, base_dir, eval_norm))
    return sites


def _extract_suite_refs(fpath, text, eval_norm):
    return {ref for site in _suite_ref_sites(fpath, text, eval_norm) for ref in site[1]}


def _case_suite_files(case, eval_norm, visibility=False):
    """{path: (text, sites)} for every file of `case` and every suite file they reach, with
    `visibility` passed to `_suite_ref_sites`."""
    queue = collections.deque()
    for dirpath, dirnames, filenames in os.walk(case.abs_dir):
        dirnames[:] = sorted(
            d
            for d in dirnames
            if d not in ("samples", "node_modules", "__pycache__")
            and not d.startswith(".")
        )
        for filename in sorted(filenames):
            if filename.startswith("."):
                continue
            queue.append(_norm_path(str(Path(dirpath) / filename)))

    files = {}
    while queue:
        fpath = queue.popleft()
        if fpath in files:
            continue
        text = _read_text_safe(fpath)
        sites = _suite_ref_sites(fpath, text, eval_norm, visibility) if text else []
        files[fpath] = (text, sites)
        for site in sites:
            for ref_path in site[1]:
                if Path(ref_path).is_file() and ref_path not in files:
                    queue.append(ref_path)
    return files


def _case_suite_references(case, eval_norm):
    return {
        ref
        for _, sites in _case_suite_files(case, eval_norm).values()
        for site in sites
        for ref in site[1]
    }


def cases_citing_suite_file(eval_abs, target_abs, suite_cases, ref_cache=None):
    """Cases in `suite_cases` whose files or helper scripts cite `target_abs`."""
    eval_norm = _norm_path(eval_abs)
    target_norm = _norm_path(target_abs)
    matched = []
    for case in suite_cases:
        if ref_cache is not None and case.abs_dir in ref_cache:
            referenced = ref_cache[case.abs_dir]
        else:
            referenced = _case_suite_references(case, eval_norm)
            if ref_cache is not None:
                ref_cache[case.abs_dir] = referenced
        hit = target_norm in referenced or any(
            not Path(ref_path).is_file() and target_norm.startswith(ref_path + os.sep)
            for ref_path in referenced
        )
        if hit:
            matched.append(case)
    return matched
