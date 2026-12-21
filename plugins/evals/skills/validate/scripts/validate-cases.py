#!/usr/bin/env python3
"""validate-cases - check a `claude plugin eval` suite without spending a cent.

    validate-cases <eval-dir> [--json]

Reads every case under <eval-dir> (a directory holding `prompt.md`, `case.yaml`,
or both, with one grader per file under `graders/`) and reports two tiers:

    FAIL  what the binary itself rejects, so the suite cannot load
    WARN  an authoring mistake the suite loads with and scores badly on

It also runs every deterministic grader (regex, tool_used, tool_order,
file_exists) offline against the case's sample answers, one JSON file per grader
at `<case>/samples/<grader-name>.json`:

    {"pass": [{"answer": ..., "why": "..."}], "fail": [{"answer": ...}]}

`answer` is what the grader reads: the target text for regex (the final reply
by default), a list of `{"tool": ..., "input": {...}}` calls for tool_used and
tool_order, and a list of created paths for file_exists. A must-pass answer the
grader rejects, or a must-fail answer it accepts, is a FAIL. A deterministic
grader with no samples is a WARN, and so is an llm or baseline grader that has
samples, since judging them needs a paid calibration run this script never
makes.

A case whose prompt starts with `/<plugin>:<skill>`, or whose tags (prompt.md
or case.yaml) name a skill, is a WARN when that skill's SKILL.md
(`<eval-dir>/../skills/<skill>/`) holds a pre-computed context line and the
case's `allowed_tools` lacks Bash. The line runs through the shell tool, and a
denied or failed command aborts the skill load. Whether Bash is there is set by
the run's `--allow-tools`, not by the case: a case cannot grant Bash itself, and
a skill's `allowed-tools` cannot widen the run's grant. So the warning claims
only that the load then depends on the run: a run granting just what its
selected cases declare has no Bash unless another case declares it. A line
counts the way Claude Code reads it: !`command` with the `!` at the start of a
line or right after whitespace, code spans included, or a line opening a ```!
block. A !`command` right after another character, such as a backtick, is
literal text and loads.

Basis for the skill-load warning: the skills page says injected commands run
through the shell tool (Bash under the default shell) and a failed or
not-allowed command aborts the whole invocation
(https://code.claude.com/docs/en/skills#how-injected-commands-run,
#when-an-injected-command-fails, #permission-checks-on-injected-commands); the
plugin-evals page says a run removes Bash unless `--allow-tools` grants it
(https://code.claude.com/docs/en/plugin-evals#grant-tools) and that a case's
`allowed_tools` or a skill's `allowed-tools` cannot widen that
(https://code.claude.com/docs/en/plugin-evals#trust-the-plugin-directory).
Recheck when either page changes how injected commands are permission-checked
or how runs grant tools.

Output is one finding per line, `<FAIL|WARN> <case>/<file>: <message>`, sorted by
case then file. A finding about the suite as a whole carries the eval dir in
place of `<case>/<file>`. `--json` prints the same findings as a JSON array of
`{level, case, file, message}` objects instead.

Exit codes:

    0  no FAIL finding (WARN findings are allowed and still printed)
    1  at least one FAIL finding
    2  usage error, or the eval dir is missing or unreadable

The YAML this reads is a bounded subset: scalars, quoted scalars, literal (`|`)
and folded (`>`) block scalars, flow lists and flow mappings, block lists
including lists of mappings, and block mappings three levels deep. Anything outside it is reported as `frontmatter not parsed
(<construct>)` at FAIL, never waved through at exit 0: a validator must not
green-light input it did not read. Simplify the file, or run the CLI, which
carries the full parser.

Drift record. CLAIM: the FAIL tier mirrors what the binary rejects - the
thirteen `prompt.md` frontmatter keys, the six grader types whose option sets are
strict, the bounds on `runs`, `max_turns`, `timeout_seconds`, `weight`, and
`env` key names, the supported `schema_version` major (1), and every field the
schema marks required: `schema_version` (a string with a leading major) and
`name`, which the binary defaults only when the case has no `case.yaml`; a
prompt, from the `prompt.md` body or `execution.prompt`; and each grader type's
required options (regex `pattern`, tool_used `tool`, tool_order `before` and
`after`, file_exists `path`, llm `criteria`, baseline `baseline_file` and
`criteria`), where a `graders/*.md` body stands in for `pattern` or `criteria`.
BASIS: the case schema and its loader read out of Claude Code 2.1.296 (the
zod object behind `invalid case.yaml: <path>: Required`, and the merge that
defaults `schema_version` and `name` only when `case.yaml` is absent), each
required-field rejection reproduced with `claude plugin eval --case`, together
with the eval-suite reference page; recheck on the next Claude Code release,
which can add a key or move a bound, and re-derive the lists from the schema
rather than patching one value. AS OF: 2026-10-09. Page:
https://code.claude.com/docs/en/plugin-evals

Drift record. CLAIM: two more `prompt.md` keys, `artifact_publish` and
`growthbook_overrides`, load but are not on the page's field table, so they are
a WARN rather than a FAIL. BASIS: the case schema read out of Claude Code
2.1.287 against the page's prompt.md field table. AS OF: 2026-10-02. Recheck
when the page lists either key, or a release drops either from the schema.

Drift record. CLAIM: the sample check grades the way the binary does - a regex
is a JavaScript RegExp built from `pattern` and `flags` (default none) and
tested against the target; `match` defaults to contains, and `count:N` counts
global matches; `input_match` is a flagless regex over each call's compact
JSON input; `min` defaults to 1 and `max` to unbounded; `tool_order` compares
the first matching call of each side; a `file_exists` glob is anchored, with
`*` inside one path segment and `**` across them. Python's `re` stands in for
the JavaScript engine: named groups are translated, the `y` and `v` flags and
any pattern `re` cannot compile are reported as not checkable (WARN), and the
two engines still differ at the edges (`\\w` and `\\b` on non-ASCII letters,
`$` before a final newline). BASIS: the grader code in Claude Code 2.1.287
read together with the grader-types table of the eval-suite reference page.
AS OF: 2026-10-01. Recheck on the next Claude Code release.

Drift record. CLAIM: a regex grader whose pattern uses `\\A`, `\\Z`, `\\z`, a
possessive quantifier, an atomic group, a `(?P<name>` group, a `(?P=name)`
backreference, a `(?#` comment or a `(?(` conditional is a FAIL naming the
grader and the token. Where `node` is on PATH, every regex grader and every
tool_used `input_match` is also compiled with JavaScript's `RegExp` and its
samples are graded by it (an `input_match` against each call input's
`JSON.stringify`), so a
pattern that does not compile, or a sample the JavaScript verdict sorts the
other way, is a FAIL. Where `bun` is on PATH the same jobs also run under
it, since node is V8 and the Bun-built `claude` binary runs the graders in
JavaScriptCore: each FAIL then names the engine, and a sample whose verdict
differs between the two engines is a FAIL naming both verdicts. With neither
engine, only the token check runs; with no `bun`, node's findings are
unchanged. BASIS: the grader's regex engine, from the regex row of
https://code.claude.com/docs/en/plugin-evals#grader-types; how that engine
reads each token, identity escapes under the `u` and `v` flags included, from
https://tc39.es/ecma262/#sec-patterns and its non-Unicode-mode amendment
https://tc39.es/ecma262/#sec-regular-expressions-patterns; the #8331 paid
run, where a `\\A` pattern sorted every sample correctly under `re` and failed
every with-plugin run; Claude Code shipping as a Bun executable, from
https://bun.com/blog/bun-joins-anthropic; Bun running JavaScriptCore and
taking `-e`, from https://bun.com/docs/runtime; and the #16623 24-run pass,
where bun reproduced every CLI verdict and node passed 14 grader verdicts the
CLI failed. AS OF: 2026-11-16. Recheck when the grader-types row names a
different engine, an ECMAScript edition changes either section, or Claude Code
ships on a runtime other than Bun.

Drift record. CLAIM: a grader or `prompt.md` whose frontmatter holds `---`
on a line other than its two delimiter lines is a FAIL naming the line. BASIS:
in the #6598 measured pass on Claude Code 2.1.316, a grader whose regex
`pattern` held `\\|---\\|` produced 0 runs with `invalid YAML frontmatter: YAML
Parse error: Unexpected EOF`; the frontmatter split in Claude Code 2.1.332 is
`/^---\\s*\\n([\\s\\S]*?)---\\s*\\n?/`, which ends the frontmatter at the first
`---` anywhere, mid-line included. AS OF: 2026-11-29. Recheck when a release
changes that split.

Drift record. CLAIM: a regex `match` must be `contains`, `not_contains` or
a `count:N` string; any other value, such as `match: false`, is a FAIL
naming the file. BASIS: the regex row of
https://code.claude.com/docs/en/plugin-evals#grader-types, and the regex
grader schema in Claude Code 2.1.332, a strict union of those two names and
a string matching `^count:\\d+$`. AS OF: 2026-11-29. Recheck when that row
names another mode.

Drift record. CLAIM: a regex `target` or an llm `focus` must be
`last_message`, `trace`, `files`, `mock_calls` or `{ source: file, path:
<path> }`; any other value, such as `focus: reply`, is a FAIL naming the file
and the field. BASIS: the "What a grader can look at" table of
https://code.claude.com/docs/en/plugin-evals#what-a-grader-can-look-at, and
Claude Code 2.1.318 refusing four debugging cases set to `focus: reply` with
`invalid case.yaml: graders.0.focus: Invalid input`. AS OF: 2026-11-05.
Recheck when that table adds or drops a value.

Drift record. CLAIM: a case.yaml `context.history_file` holding more than one
record is a FAIL unless the records form one chain: each has a `uuid`, the
first has `parentUuid: null`, and each later one has the previous record's
`uuid`. A record that is not JSON is a FAIL too. A record whose `type` is not
`user`, `assistant` or `system` and that carries no `uuid`, such as a `summary`
or `file-history-snapshot` line, is off the chain and skipped. BASIS: the
plugin-evals page's case.yaml field table says only "A `.jsonl` transcript in
the case directory to resume" (https://code.claude.com/docs/en/plugin-evals,
read 2026-11-06); the
chain rule is the #13860 report of Claude Code 2.1.319's resume warning, which
says the loader walks `parentUuid` back from the last record, and the adhd
cases it found, where an unchained transcript resumed only its last record. AS
OF: 2026-11-06. Recheck when the page documents the history file's record
shape, or a release resumes an unchained file whole.

Python 3.8+, standard library only: these scripts run from a consumer checkout
where no third-party package is provisioned.
"""

from __future__ import annotations

import argparse
import importlib.util
import json
import os
import re
import shutil
import subprocess
import sys
from glob import escape as glob_escape
from pathlib import Path, PurePath
from typing import Any, NamedTuple, cast

MIN_PYTHON = (3, 8)

CASE_SKILLS_PY = str(Path(__file__).resolve().parents[3] / "scripts" / "case_skills.py")


def _load_case_skills(path=CASE_SKILLS_PY):
    spec = importlib.util.spec_from_file_location("evals_case_skills", path)
    module = importlib.util.module_from_spec(spec)
    sys.modules[spec.name] = module
    spec.loader.exec_module(module)
    return module


case_skills = _load_case_skills()
_covers_spec = importlib.util.spec_from_file_location(
    "evals_case_covers", Path(CASE_SKILLS_PY).with_name("case_covers.py")
)
if _covers_spec is None or _covers_spec.loader is None:
    raise ImportError("cannot load case_covers.py")
case_covers: Any = importlib.util.module_from_spec(_covers_spec)
sys.modules[_covers_spec.name] = case_covers
_covers_spec.loader.exec_module(case_covers)
REFERENCE_KINDS = case_skills.REFERENCE_KINDS

PROMPT_KEYS = frozenset(
    [
        "schema_version",
        "name",
        "description",
        "tags",
        "plugins",
        "runs",
        "expected_outcome",
        "model",
        "max_turns",
        "timeout_seconds",
        "allowed_tools",
        "append_system_prompt",
        "env",
    ]
)

UNDOCUMENTED_PROMPT_KEYS = frozenset(["artifact_publish", "growthbook_overrides"])

EXECUTION_KEYS = ("max_turns", "timeout_seconds", "allowed_tools", "env")

GRADER_TYPES = ("regex", "tool_order", "tool_used", "file_exists", "llm", "baseline")
TYPE_MESSAGE = 'frontmatter must include "type:" ({})'.format(
    " | ".join(["regex", "tool_order", "tool_used", "file_exists", "llm", "baseline"])
)

GRADER_COMMON = frozenset(["type", "weight", "arm", "name"])
GRADER_FIELDS = {
    "regex": frozenset(["pattern", "flags", "match", "target"]),
    "tool_used": frozenset(["tool", "input_match", "min", "max"]),
    "tool_order": frozenset(["before", "after"]),
    "file_exists": frozenset(["path", "exists"]),
    "llm": frozenset(["criteria", "focus"]),
    "baseline": frozenset(["baseline_file", "criteria"]),
}
JUDGE_TYPES = frozenset(["llm", "baseline"])
ARMS = ("with-only", "both")

LOOK_AT_FIELD = {"regex": "target", "llm": "focus"}
LOOK_AT_NAMES = ("last_message", "trace", "files", "mock_calls")
LOOK_AT_MESSAGE = " | ".join(LOOK_AT_NAMES) + " | { source: file, path: <path> }"

MATCH_NAMES = ("contains", "not_contains")
MATCH_MESSAGE = " | ".join(MATCH_NAMES) + " | count:N"

READ_ONLY_TOOLS = frozenset(
    [
        "Read",
        "Glob",
        "Grep",
        "NotebookRead",
        "Skill",
        "AskUserQuestion",
        "Agent",
        "TodoWrite",
        "TaskCreate",
        "TaskGet",
        "TaskList",
        "TaskUpdate",
        "TaskStop",
    ]
)

REMOVED_TOOLS = frozenset(["TaskOutput"])

PRECOMPUTED = re.compile(r"(?:^|(?<=\s))!`[^`\n]+`|^[ \t]*```!", re.MULTILINE)
SLASH_SKILL = re.compile(r"^\s*/(?:[\w.-]+:)?([\w-]+(?:\.[\w-]+)*)(?=[\s:,.;]|$)")
SKILL_NAME = re.compile(r"^[\w-][\w.-]*$")
PLUGIN_DIR_NAME = re.compile(r"[A-Za-z0-9][A-Za-z0-9_-]*")

BOUNDS = (("runs", 1, 50), ("max_turns", 1, 200), ("timeout_seconds", 1, 3600))

SCHEMA_MAJOR = 1
SCHEMA_MAJOR_PREFIX = re.compile(r"^\s*([+-]?[0-9]+)")

GRADER_REQUIRED = {
    "regex": ("pattern",),
    "tool_used": ("tool",),
    "tool_order": ("before", "after"),
    "file_exists": ("path",),
    "llm": ("criteria",),
    "baseline": ("baseline_file", "criteria"),
}
BODY_FIELD = {"regex": "pattern", "llm": "criteria", "baseline": "criteria"}

ESCAPES = {"\\": "\\", '"': '"', "/": "/", "n": "\n", "t": "\t", "r": "\r"}

ENV_KEY = re.compile(r"^EVAL_[A-Z0-9_]*$")
KEY_LINE = re.compile(r"^([A-Za-z_][A-Za-z0-9_.\-]*)[ \t]*:(?:[ \t]+(.*))?$")
BLOCK_HEADER = re.compile(
    r"^(?P<style>[|>])"
    r"(?:(?P<indent_a>[1-9])(?P<chomp_a>[-+])?|(?P<chomp_b>[-+])(?P<indent_b>[1-9])?)?"
    r"(?:[ \t]+#.*)?$"
)
INT_SCALAR = re.compile(r"^[-+]?[0-9]+$")
FLOAT_SCALAR = re.compile(r"^[-+]?[0-9]*\.[0-9]+$")

SKIP_DIRS = frozenset(["results", "mocks", "graders", "node_modules", "__pycache__"])

SAMPLES_DIR = "samples"
SAMPLE_KEYS = ("pass", "fail")
DETERMINISTIC_TYPES = frozenset(["regex", "tool_used", "tool_order", "file_exists"])

JS_FLAGS = {"i": re.IGNORECASE, "m": re.MULTILINE, "s": re.DOTALL}
NEUTRAL_FLAGS = frozenset("gdu")
COUNT_MATCH = re.compile(r"^count:([0-9]+)$")
JS_NAMED_GROUP = re.compile(r"\(\?<(?![=!])")
JS_NAMED_BACKREF = re.compile(r"\\k<([A-Za-z_][A-Za-z0-9_]*)>")
GLOB_SPECIAL = frozenset(".+^${}()|[]\\")

PY_ONLY_ESCAPES = frozenset("AZz")
PY_ONLY_GROUPS = (
    ("(?>", "atomic group (?>"),
    ("(?P<", "named group (?P<"),
    ("(?P=", "named backreference (?P="),
    ("(?P>", "named group call (?P>"),
    ("(?#", "comment group (?#"),
    ("(?(", "conditional group (?("),
)
BRACE_QUANTIFIER = re.compile(r"\{[0-9]+(?:,[0-9]*)?\}")

JS_ENGINES = ("node", "bun")
NODE_TIMEOUT_SECONDS = 30
NODE_PROBE = r"""
let raw = "";
process.stdin.setEncoding("utf8");
process.stdin.on("data", (chunk) => (raw += chunk));
process.stdin.on("end", () => {
  const results = JSON.parse(raw).map((job) => {
    let regex;
    let counter;
    try {
      regex = new RegExp(job.pattern, job.flags);
      const flags = job.flags.includes("g") ? job.flags : job.flags + "g";
      counter = new RegExp(job.pattern, flags);
    } catch (error) {
      return { error: String(error.message) };
    }
    return {
      answers: job.answers.map((answer) => {
        if (Array.isArray(answer)) {
          const count = answer.filter((input) => {
            regex.lastIndex = 0;
            return regex.test(JSON.stringify(input));
          }).length;
          return { found: count > 0, count };
        }
        regex.lastIndex = 0;
        const found = regex.test(answer);
        counter.lastIndex = 0;
        let count = 0;
        for (const _ of answer.matchAll(counter)) count += 1;
        return { found, count };
      }),
    };
  });
  process.stdout.write(JSON.stringify(results));
});
"""


class ParseError(Exception):
    """A construct outside the supported YAML subset."""

    def __init__(self, construct):
        Exception.__init__(self, construct)
        self.construct = construct


class UnmirroredError(Exception):
    """A grader setting this script cannot reproduce offline."""


Unmirrored = UnmirroredError


def _prepare(text):
    """Indented lines with comments and blanks dropped, each block scalar
    folded into its header line as the double-quoted scalar it reads as."""
    raw_lines = text.splitlines()
    prepared = []
    index = 0
    while index < len(raw_lines):
        raw = raw_lines[index]
        index += 1
        stripped = raw.strip()
        if not stripped or stripped.startswith("#"):
            continue
        body = raw.lstrip(" ")
        if body[:1] == "\t" or "\t" in raw[: len(raw) - len(body)]:
            raise ParseError("tab indentation")
        if stripped in ("---", "..."):
            raise ParseError("document marker")
        if stripped.startswith("<<:"):
            raise ParseError("merge key")
        indent = len(raw) - len(body)
        block = _block_header(indent, stripped)
        if block is not None:
            head, header, parent = block
            value, index = _read_block_scalar(raw_lines, index, parent, header)
            stripped = head + _double_quoted(value)
        prepared.append((indent, stripped))
    return prepared


def _block_header(indent, stripped):
    """(text before the indicator, header match, parent indent) for a line
    whose value is a block scalar, else None."""
    head, rest, parent = "", stripped, indent
    if stripped == "-" or stripped.startswith("- "):
        rest = stripped[1:].lstrip(" ")
        head = stripped[: len(stripped) - len(rest)]
    key = KEY_LINE.match(rest)
    if key:
        if key.group(2) is None:
            return None
        if head:
            parent = indent + len(head)
        head += rest[: key.start(2)]
        rest = key.group(2)
    header = BLOCK_HEADER.match(rest)
    if header is None:
        return None
    return head, header, parent


def _scan_block_scalar(
    lines: list[str], index: int, parent: int, content_indent: int | None
) -> tuple[int, int | None]:
    leading_width = 0
    end = index
    while end < len(lines):
        line = lines[end]
        if line.strip():
            width = len(line) - len(line.lstrip(" "))
            if content_indent is None:
                if width <= parent:
                    break
                if leading_width > width:
                    raise ParseError("block scalar")
                content_indent = width
            elif width < content_indent:
                break
        elif content_indent is None:
            leading_width = max(leading_width, len(line))
        end += 1
    return end, content_indent


def _format_block_scalar(texts: list[str | None], style: str, chomp: str) -> str:
    trailing = 0
    while trailing < len(texts) and texts[len(texts) - 1 - trailing] is None:
        trailing += 1
    texts = texts[: len(texts) - trailing]
    if not texts:
        return "\n" * trailing if chomp == "+" else ""
    if style == "|":
        value = "\n".join("" if text is None else text for text in texts)
    else:
        value = _fold(texts)
    if chomp == "-":
        return value
    if chomp == "+":
        return value + "\n" * (1 + trailing)
    return value + "\n"


def _read_block_scalar(lines, index, parent, header):
    """The value of the block scalar whose content starts at lines[index], and
    the index of the first line after it, per YAML 1.2.2 chapter 8.1."""
    digit = header.group("indent_a") or header.group("indent_b")
    chomp = header.group("chomp_a") or header.group("chomp_b") or ""
    initial_indent = parent + int(digit) if digit else None
    end, content_indent = _scan_block_scalar(lines, index, parent, initial_indent)
    if content_indent is None:
        return "", end
    texts: list[str | None] = [
        None
        if not line.strip() and len(line) <= content_indent
        else line[content_indent:]
        for line in lines[index:end]
    ]
    return _format_block_scalar(texts, header.group("style"), chomp), end


def _fold(texts):
    folded = ""
    previous = None
    empty = 0
    for text in texts:
        if text is None:
            empty += 1
            continue
        if previous is None:
            folded += "\n" * empty
        elif previous.startswith((" ", "\t")) or text.startswith((" ", "\t")):
            folded += "\n" * (1 + empty)
        else:
            folded += "\n" * empty if empty else " "
        folded += text
        previous = text
        empty = 0
    return folded


def _double_quoted(value):
    for char, escape in (
        ("\\", "\\\\"),
        ('"', '\\"'),
        ("\n", "\\n"),
        ("\t", "\\t"),
        ("\r", "\\r"),
    ):
        value = value.replace(char, escape)
    return f'"{value}"'


def _scalar(text):
    if text in ("null", "~", ""):
        return None
    if text in ("true", "True"):
        return True
    if text in ("false", "False"):
        return False
    if INT_SCALAR.match(text):
        return int(text)
    if FLOAT_SCALAR.match(text):
        return float(text)
    return text


def _read_quoted(text, start):
    quote = text[start]
    index = start + 1
    chars = []
    while index < len(text):
        char = text[index]
        if quote == '"' and char == "\\":
            if index + 1 >= len(text):
                break
            following = text[index + 1]
            if following not in ESCAPES:
                raise ParseError("unsupported escape")
            chars.append(ESCAPES[following])
            index += 2
            continue
        if char == quote:
            if quote == "'" and text[index + 1 : index + 2] == "'":
                chars.append("'")
                index += 2
                continue
            return "".join(chars), index + 1
        chars.append(char)
        index += 1
    raise ParseError("quoted scalar spanning lines")


def _is_key_separator(text, index):
    """True when the colon at `index` ends a flow-mapping key.

    A colon inside a plain scalar is content, not a delimiter: YAML makes it a
    separator only where what follows ends the scalar, which is what keeps
    `{ EVAL_URL: https://example.com }` and `{ EVAL_AT: 12:30 }` intact.
    """
    return text[index + 1 : index + 2] in ("", " ", "\t", ",", "]", "}")


def _place_flow_value(
    opener: str, container: Any, pending_key: str | None, value: Any
) -> None:
    if opener == "[":
        container.append(value)
        return
    if pending_key is None:
        raise ParseError("flow mapping entry without a key")
    container[pending_key] = value


def _flush_flow_scalar(
    buffer: list[str], opener: str, container: Any, pending_key: str | None
) -> None:
    raw = "".join(buffer).strip()
    buffer[:] = []
    if raw != "":
        _place_flow_value(opener, container, pending_key, _unmark_scalar(raw))


def _read_flow(text, start):
    opener = text[start]
    closer, container = ("]", []) if opener == "[" else ("}", {})
    index = start + 1
    pending_key = None
    buffer: list[str] = []

    while index < len(text):
        char = text[index]
        if char in "\"'":
            value, index = _read_quoted(text, index)
            buffer.append("\0Q")
            buffer.append(value)
            continue
        if char in "[{":
            value, index = _read_flow(text, index)
            _place_flow_value(opener, container, pending_key, value)
            pending_key = None
            buffer[:] = []
            continue
        if char == ":" and opener == "{" and _is_key_separator(text, index):
            if pending_key is not None:
                raise ParseError("flow mapping entry with two key separators")
            raw = "".join(buffer).strip()
            buffer[:] = []
            pending_key = _unmark(raw)
            index += 1
            continue
        if char == ",":
            _flush_flow_scalar(buffer, opener, container, pending_key)
            pending_key = None
            index += 1
            continue
        if char == closer:
            _flush_flow_scalar(buffer, opener, container, pending_key)
            return container, index + 1
        if char in "]}":
            raise ParseError("mismatched flow collection")
        if char in "&*!":
            raise ParseError(_construct_for(char))
        buffer.append(char)
        index += 1
    raise ParseError("flow collection spanning lines")


def _unmark(raw):
    return raw[2:] if raw.startswith("\0Q") else raw


def _unmark_scalar(raw):
    if raw.startswith("\0Q"):
        return raw[2:]
    return _scalar(raw)


def _construct_for(char):
    return {"&": "anchor", "*": "alias", "!": "tag"}[char]


def _parse_value(text):
    text = text.strip()
    if text == "":
        return None
    first = text[0]
    if first in "&*!":
        raise ParseError(_construct_for(first))
    if first in "|>":
        raise ParseError("block scalar")
    if first in "[{":
        value, index = _read_flow(text, 0)
        trailing = text[index:].strip()
        if trailing and not trailing.startswith("#"):
            raise ParseError("trailing content after a flow collection")
        return value
    if first in "\"'":
        value, index = _read_quoted(text, 0)
        trailing = text[index:].strip()
        if trailing and not trailing.startswith("#"):
            raise ParseError("trailing content after a quoted scalar")
        return value
    comment = text.find(" #")
    if comment != -1:
        text = text[:comment].rstrip()
    if re.search(r":(\s|$)", text):
        raise ParseError(
            "unquoted value holding `: `, which YAML reads as a mapping; quote it"
        )
    return _scalar(text)


def _parse_block(lines, index, indent, depth):
    if lines[index][1].startswith("-"):
        return _parse_sequence(lines, index, indent, depth)
    return _parse_mapping(lines, index, indent, depth)


def _parse_mapping(lines, index, indent, depth):
    if depth > 3:
        raise ParseError("nesting deeper than three levels")
    mapping = {}
    while index < len(lines):
        line_indent, content = lines[index]
        if line_indent < indent:
            break
        if line_indent > indent:
            raise ParseError("inconsistent indentation")
        if content.startswith("- "):
            raise ParseError("sequence item where a mapping key was expected")
        match = KEY_LINE.match(content)
        if not match:
            raise ParseError("unsupported line")
        key, inline = match.group(1), match.group(2)
        index += 1
        if inline is None or inline.strip() == "":
            nested = index < len(lines) and lines[index][0] > line_indent
            if nested:
                mapping[key], index = _parse_block(
                    lines, index, lines[index][0], depth + 1
                )
            else:
                mapping[key] = None
        else:
            mapping[key] = _parse_value(inline)
    return mapping, index


def _parse_sequence(lines, index, indent, depth):
    items = []
    while index < len(lines):
        line_indent, content = lines[index]
        if line_indent < indent or not content.startswith("-"):
            break
        if line_indent > indent:
            raise ParseError("inconsistent indentation")
        body = content[1:]
        offset = 1 + (len(body) - len(body.lstrip(" ")))
        body = body.strip()
        if body.startswith("-"):
            raise ParseError("nested sequence")
        index += 1
        if body == "":
            if index < len(lines) and lines[index][0] > line_indent:
                if lines[index][1].startswith("-"):
                    raise ParseError("nested sequence")
                item, index = _parse_block(lines, index, lines[index][0], depth)
                items.append(item)
                continue
            items.append(None)
            continue
        if KEY_LINE.match(body):
            item_indent = line_indent + offset
            spliced = [(item_indent, body), *lines[index:]]
            item, consumed = _parse_mapping(spliced, 0, item_indent, depth)
            items.append(item)
            index += consumed - 1
            continue
        items.append(_parse_value(body))
    return items, index


def parse_yaml(text):
    """Parse a YAML-subset document into a dict. Raises ParseError otherwise."""
    lines = _prepare(text)
    if not lines:
        return {}
    if lines[0][0] != 0:
        raise ParseError("inconsistent indentation")
    value, index = _parse_block(lines, 0, 0, 1)
    if index != len(lines):
        raise ParseError("unsupported line")
    if not isinstance(value, dict):
        raise ParseError("top-level sequence")
    return value


class DelimiterInFrontmatterError(ParseError):
    """A `---` inside a frontmatter line, which the binary cannot load."""

    def __init__(self, line_number):
        ParseError.__init__(self, f"`---` inside line {line_number}")
        self.line_number = line_number


DelimiterInFrontmatter = DelimiterInFrontmatterError


def split_markdown(text):
    lines = text.splitlines()
    if not lines or lines[0].strip() != "---":
        return None, text
    for index in range(1, len(lines)):
        if lines[index].strip() == "---":
            break
    else:
        raise ParseError("unterminated frontmatter")
    for inner in range(1, index):
        if "---" in lines[inner]:
            raise DelimiterInFrontmatter(inner + 1)
    return "\n".join(lines[1:index]), "\n".join(lines[index + 1 :])


def split_frontmatter(text):
    return split_markdown(text)[0]


class Finding:
    def __init__(self, level, case, path, message):
        self.level = level
        self.case = case
        self.path = path
        self.message = message

    def location(self):
        if self.case and self.path:
            return self.case + "/" + self.path
        return self.case or self.path

    def line(self):
        return f"{self.level} {self.location()}: {self.message}"

    def as_dict(self):
        return {
            "level": self.level,
            "case": self.case,
            "file": self.path,
            "message": self.message,
        }

    def sort_key(self):
        return (self.case, self.path, self.level, self.message)


def unparsed(case, path, error):
    if isinstance(error, DelimiterInFrontmatter):
        return Finding(
            "FAIL",
            case,
            path,
            f"frontmatter not loadable: line {error.line_number} holds `---`, which `claude plugin"
            " eval` rejects (invalid YAML frontmatter); spell it another way,"
            " such as `-{3}` in a regex",
        )
    return Finding(
        "FAIL",
        case,
        path,
        f"frontmatter not parsed ({error.construct}); simplify or run the CLI",
    )


def discover_cases(eval_dir):
    cases = []
    for dirpath, dirnames, filenames in os.walk(eval_dir):
        dirnames[:] = sorted(
            name
            for name in dirnames
            if name not in SKIP_DIRS and not name.startswith(".")
        )
        if dirpath == eval_dir:
            continue
        if "prompt.md" in filenames or "case.yaml" in filenames:
            cases.append(dirpath)
            dirnames[:] = []
    return sorted(cases)


def read_text(path):
    with Path(path).open("r", encoding="utf-8") as handle:
        return handle.read()


def read_case_yaml(path):
    """case.yaml's keys, read past a leading `---` document marker."""
    text = read_text(path)
    if text.lstrip().startswith("---"):
        text = text.lstrip()[3:]
    return parse_yaml(text)


def check_bounds(fields, case, findings):
    """Bounds the binary enforces on the effective (merged) run fields."""
    for key, low, high in BOUNDS:
        if key not in fields:
            continue
        value, path = fields[key]
        if not isinstance(value, int) or isinstance(value, bool):
            message = f'{key} "{value}" is not a number'
        elif value > high:
            message = f"{key} {value} over the maximum {high}"
        elif value < low:
            message = f"{key} {value} below the minimum {low}"
        else:
            continue
        findings.append(Finding("FAIL", case, path, message))

    if "env" not in fields:
        return
    value, path = fields["env"]
    if not isinstance(value, dict):
        findings.append(Finding("FAIL", case, path, "env must be a mapping"))
        return
    for key in sorted(value):
        if not ENV_KEY.match(str(key)):
            findings.append(
                Finding(
                    "FAIL",
                    case,
                    path,
                    f'env key "{key}" must match EVAL_[A-Z0-9_]* or the case\'s '
                    "runs fail",
                )
            )


def check_schema_version(value, case, path, findings):
    """FAIL a schema_version that is not a string, has no leading major, or has
    a major newer than the binary supports."""
    if not isinstance(value, str):
        findings.append(
            Finding(
                "FAIL",
                case,
                path,
                'schema_version must be a quoted string such as "1.1"',
            )
        )
        return
    match = SCHEMA_MAJOR_PREFIX.match(value.split(".")[0])
    if not match:
        findings.append(
            Finding(
                "FAIL",
                case,
                path,
                f'schema_version "{value}" is not a valid version string',
            )
        )
    elif int(match.group(1)) > SCHEMA_MAJOR:
        findings.append(
            Finding(
                "FAIL",
                case,
                path,
                f'schema_version "{value}" is a major newer than {SCHEMA_MAJOR}, which the binary '
                "refuses",
            )
        )


def check_identity(identity, prompt, prompt_file, case, findings):
    """FAIL a case missing a field the binary requires once the files merge."""
    for key in ("schema_version", "name"):
        if key not in identity:
            findings.append(
                Finding(
                    "FAIL",
                    case,
                    "case.yaml",
                    f'"{key}" is required; set it in case.yaml or in prompt.md '
                    "frontmatter",
                )
            )
    if "schema_version" in identity:
        value, path = identity["schema_version"]
        check_schema_version(value, case, path, findings)
    if "name" in identity:
        value, path = identity["name"]
        if not isinstance(value, str) or not value:
            findings.append(
                Finding("FAIL", case, path, "name must be a non-empty string")
            )
    if not prompt:
        findings.append(
            Finding(
                "FAIL",
                case,
                prompt_file,
                "no prompt; write it as the prompt.md body or as execution.prompt "
                "in case.yaml",
            )
        )


def check_tools(fields, case, findings):
    if "allowed_tools" not in fields:
        return False
    value, path = fields["allowed_tools"]
    if not isinstance(value, list):
        findings.append(Finding("FAIL", case, path, "allowed_tools must be a list"))
        return False
    tools = [str(tool) for tool in value if str(tool) not in READ_ONLY_TOOLS]
    gated = [tool for tool in tools if tool not in REMOVED_TOOLS]
    for tool in tools:
        if tool in REMOVED_TOOLS:
            findings.append(
                Finding(
                    "WARN",
                    case,
                    path,
                    f"allowed_tools lists {tool}, which Claude Code removed; no grant "
                    "restores it, so drop it or rewrite the case",
                )
            )
    for tool in gated:
        findings.append(
            Finding(
                "WARN",
                case,
                path,
                f"allowed_tools lists {tool}, which a case cannot grant itself; pass "
                "--allow-tools or the tool is removed from the session",
            )
        )
    return bool(gated)


def skills_named(prompt, tags):
    names = []
    match = SLASH_SKILL.match(prompt)
    if match:
        names.append(match.group(1))
    if isinstance(tags, list):
        names += [str(tag) for tag in tags]
    return [name for name in dict.fromkeys(names) if SKILL_NAME.match(name)]


def containment_root(eval_dir):
    here = Path(eval_dir)
    while True:
        if (here / ".claude-plugin" / "plugin.json").is_file() or (
            here / "plugin.json"
        ).is_file():
            return str(here)
        parent = here.parent
        if parent == here:
            return str(Path(eval_dir).parent)
        here = parent


def _within(parent, path):
    try:
        Path(path).relative_to(parent)
        return True
    except ValueError:
        return False


def case_plugins(yaml_data, prompt_fm):
    """A case's effective `plugins` field and the file it comes from, prompt.md
    frontmatter over case.yaml, or None when neither sets it."""
    for data, path in ((prompt_fm, "prompt.md"), (yaml_data, "case.yaml")):
        if isinstance(data, dict) and "plugins" in data:
            return data["plugins"], path
    return None


def sibling_root(eval_dir):
    """The plugin a suite's sibling entries climb out of, or None: the suite's
    parent directory, when it is also the suite's containment root. A copy of
    the suite's plugin gets its siblings beside it, so a suite under any other
    root, such as one holding its own plugin.json, loads no sibling."""
    suite = Path(eval_dir).resolve()
    if Path(containment_root(str(suite))).resolve() != suite.parent:
        return None
    return suite.parent


def sibling_plugin(root, case_dir, entry):
    """The resolved directory of the sibling plugin a `plugins` entry names, or
    None. The binary loads a plugin beside the root (sibling_root) only when
    the suite runs from their shared parent: claude plugin eval <parent>
    --eval-dir <plugin>/<eval dir>. That parent often holds copies of the two
    side by side, so the entry must still name the sibling there: a relative
    path that, read from the case's directory, climbs to the parent and no
    further through no symlink, ending in a plain directory name (letters,
    digits, '_', '-') that holds .claude-plugin/plugin.json and reaches it
    through no symlink. An absolute entry, a symlink, or a climb through the
    parent's own name names the sibling only in this checkout."""
    if root is None or PurePath(entry).anchor:
        return None
    real_root, real_case = Path(root).resolve(), Path(case_dir).resolve()
    if real_root not in real_case.parents:
        return None
    path = []
    for part in real_case.relative_to(real_root).parts + PurePath(entry).parts:
        if part == ".." and path and path[-1] != "..":
            path.pop()
        else:
            path.append(part)
    if len(path) != 2 or path[0] != ".." or not PLUGIN_DIR_NAME.fullmatch(path[1]):
        return None
    step = real_case
    for part in PurePath(entry).parts:
        step /= part
        if step.is_symlink():
            return None
    sibling = real_root.parent / path[1]
    manifest = sibling / ".claude-plugin" / "plugin.json"
    if (
        not manifest.is_file()
        or manifest.resolve() != manifest
        or sibling.samefile(real_root)
    ):
        return None
    return sibling


def case_siblings(root: Path | None, case_dir: str) -> set[Path]:
    """The resolved directories of the sibling plugins one case loads beside
    the plugin at root (sibling_root). A file that does not parse sets no
    `plugins` field."""
    yaml_data = prompt_fm = None
    yaml_path = Path(case_dir) / "case.yaml"
    prompt_path = Path(case_dir) / "prompt.md"
    try:
        if yaml_path.is_file():
            yaml_data = read_case_yaml(yaml_path)
    except (ParseError, OSError):
        pass
    try:
        if prompt_path.is_file():
            block = split_frontmatter(read_text(prompt_path))
            prompt_fm = None if block is None else parse_yaml(block)
    except (ParseError, OSError):
        pass
    plugins = case_plugins(yaml_data, prompt_fm)
    value: object = plugins[0] if plugins else None
    found: set[Path] = set()
    for entry in cast("list[object]", value) if isinstance(value, list) else ():
        sibling = isinstance(entry, str) and sibling_plugin(root, case_dir, entry)
        if sibling:
            found.add(sibling)
    return found


def sibling_plugins(eval_dir: str) -> list[str]:
    """The resolved directories of the sibling plugins the suite's cases load,
    sorted."""
    root = sibling_root(eval_dir)
    found: set[str] = set()
    for case_dir in cast("list[str]", discover_cases(eval_dir)):
        found.update(str(sibling) for sibling in case_siblings(root, case_dir))
    return sorted(found)


class SuiteContext(NamedTuple):
    eval_dir: str
    containment: str | None
    references: str | None
    findings: list[Any]
    js_jobs: list[Any]


class CasePromptData(NamedTuple):
    prompt: str
    prompt_file: str
    tags: Any
    tag_sources: list[Any]


class RegexField(NamedTuple):
    name: str
    field: str
    pattern: Any
    flags: str = ""


def check_plugins(case_dir, suite: SuiteContext, value, case, path):
    """FAIL a `plugins` entry the binary refuses at load: one outside the
    containment root that is not a sibling plugin (sibling_plugin), or one
    inside the eval directory or covering the case that is neither the root
    itself nor a subdirectory of the case. An entry elsewhere under the root,
    such as a nested plugin, loads. Containment
    rule source: the "Run the plugin eval" step log of
    https://github.com/melodic-software/claude-code-plugins/actions/runs/41894661524
    (as of 2026-11-04), and the case loader of Claude Code 2.1.332, which
    refuses only entries under the eval directory that do not sit in their
    own case subdirectory (as of 2026-11-29); recheck when the CLI's
    containment-root message changes."""
    if not isinstance(value, list) or suite.containment is None:
        return
    real_root = Path(suite.containment).resolve()
    real_case = Path(case_dir).resolve()
    real_eval = Path(suite.eval_dir).resolve()
    for entry in value:
        if not isinstance(entry, str):
            continue
        target = (Path(case_dir) / entry).resolve()
        if not _within(real_root, target):
            if sibling_plugin(sibling_root(suite.eval_dir), case_dir, entry):
                continue
            message = (
                "it resolves outside the plugin under evaluation, and outside it "
                "only a sibling plugin loads: a directory beside it, when it is "
                "the suite's parent, that has a plain name (letters, digits, "
                "'_', '-') and reaches .claude-plugin/plugin.json through no "
                "symlink, named by a relative path that climbs to their shared "
                "parent and no further through no symlink"
            )
        elif PurePath(entry).anchor:
            message = (
                "it is an absolute path, which names the plugin in this checkout "
                "only, so it does not resolve in CI's copy of the plugin; name it "
                "relative to the case's directory"
            )
        elif (
            target == real_root
            or (target != real_case and _within(real_case, target))
            or (not _within(real_eval, target) and not _within(target, real_case))
        ):
            continue
        else:
            message = (
                "a second plugin must sit in a subdirectory of the case's own "
                "directory when it lies inside the eval directory or covers the case"
            )
        suite.findings.append(
            Finding(
                "FAIL",
                case,
                path,
                f'plugins entry "{entry}" is not loadable: {message}',
            )
        )


CHAIN_RECORD_TYPES = ("user", "assistant", "system")


def on_history_chain(record):
    """Whether a history record belongs on the uuid/parentUuid chain: every
    message record, and any other record that carries a uuid. A non-message
    record with no uuid (a `summary` or `file-history-snapshot` line) is off
    the chain and skipped."""
    if not isinstance(record, dict):
        return True
    return record.get("type") in CHAIN_RECORD_TYPES or "uuid" in record


def history_chain_records(records):
    return [
        (number, record)
        for number, record in enumerate(records, start=1)
        if on_history_chain(record)
    ]


def history_chain_break(records):
    """The first chain record that breaks the uuid/parentUuid chain, as
    (1-based record number, problem), or None when every link holds."""
    seen = set()
    previous = None
    for number, record in history_chain_records(records):
        uuid = record.get("uuid") if isinstance(record, dict) else None
        if not isinstance(uuid, str) or not uuid:
            return number, "has no uuid"
        if uuid in seen:
            return number, f'repeats uuid "{uuid}"'
        seen.add(uuid)
        expected = previous
        if "parentUuid" not in record or record["parentUuid"] != expected:
            if expected is None:
                return number, "is the first record and needs parentUuid null"
            return number, f'needs parentUuid "{expected}", the previous record\'s uuid'
        previous = uuid
    return None


def _parse_history_lines(lines: list[str]) -> tuple[list[Any] | None, int | None]:
    records: list[Any] = []
    number = 0
    try:
        for line in lines:
            if not line.strip():
                continue
            number += 1
            records.append(json.loads(line))
    except ValueError:
        return None, number
    return records, None


def check_history_chain(case_dir, case, history_file, findings):
    """FAIL a multi-record history_file whose records are not one chain."""
    if not isinstance(history_file, str) or not history_file:
        return
    try:
        lines = read_text(str(Path(case_dir) / history_file)).split("\n")
    except (OSError, ValueError):
        return
    records, bad_number = _parse_history_lines(lines)
    if records is None:
        findings.append(
            Finding(
                "FAIL",
                case,
                history_file,
                f"history_file record {bad_number} is not JSON, so the transcript "
                "cannot resume",
            )
        )
        return
    if len(history_chain_records(records)) < 2:
        return
    broken = history_chain_break(records)
    if broken is None:
        return
    broken_num, broken_msg = broken
    findings.append(
        Finding(
            "FAIL",
            case,
            history_file,
            f"history_file record {broken_num} {broken_msg}; the resume walks parentUuid back from "
            "the last record, so every record before the break is dropped. "
            "Chain them: a uuid on each record, parentUuid null on the first "
            "and the previous record's uuid on each later one",
        )
    )


def check_skill_bash(plugin_root, fields, prompt_data: CasePromptData, case, findings):
    """WARN when a named skill's pre-computed context line has no Bash grant."""
    value, path = fields.get("allowed_tools", ([], prompt_data.prompt_file))
    if isinstance(value, list) and any(
        str(tool).split("(", 1)[0].strip() == "Bash" for tool in value
    ):
        return
    for skill in skills_named(prompt_data.prompt, prompt_data.tags):
        skill_md = str(Path(plugin_root) / "skills" / skill / "SKILL.md")
        try:
            text = read_text(skill_md)
        except (OSError, ValueError):
            continue
        if PRECOMPUTED.search(text):
            findings.append(
                Finding(
                    "WARN",
                    case,
                    path,
                    f"skills/{skill}/SKILL.md has a pre-computed context line, which "
                    "loads only when the run grants Bash (--allow-tools); this "
                    "case does not declare Bash, so a run granting only what its "
                    "selected cases declare fails the skill load unless another "
                    "case declares Bash",
                )
            )
            return


CONTEXT_PATHS = ("scaffold_script", "history_file", "add_dirs")


def plugins_root(eval_dir):
    here = Path(eval_dir)
    while True:
        parent = here.parent
        if parent == here:
            return None
        if parent.name == "plugins":
            return str(parent)
        here = parent


def missing_reference(root, kind, plugin, name, prefix=False):
    parts = REFERENCE_KINDS[kind](plugin, name)
    root_path = Path(root)
    if root_path.joinpath(*parts).is_file():
        return None
    if prefix:
        wanted = REFERENCE_KINDS[kind](glob_escape(plugin), glob_escape(name) + "*")
        if any(root_path.glob("/".join(wanted))):
            return None
        parts = REFERENCE_KINDS[kind](plugin, name + "*")
    return "/".join(("plugins", *parts))


def check_context_paths(case_dir, context, case, findings):
    for field in CONTEXT_PATHS:
        value = context.get(field)
        for entry in value if isinstance(value, list) else [value]:
            if not isinstance(entry, str) or not entry:
                continue
            if (Path(case_dir) / entry).exists():
                continue
            findings.append(
                Finding(
                    "FAIL",
                    case,
                    "case.yaml",
                    f'context.{field} "{entry}" names no file or directory in the case '
                    "directory",
                )
            )


def check_covers(
    case_dir: str, eval_dir: str, root: str | None, case: str, findings: list[Any]
) -> None:
    """FAIL a covers.txt that does not parse, or whose entry names no file or heading."""
    try:
        entries = case_covers.read_covers(case_dir)
    except (OSError, ValueError) as error:
        findings.append(Finding("FAIL", case, case_covers.COVERS_FILE, str(error)))
        return
    if entries is None or root is None:
        return
    try:
        plugin = Path(eval_dir).resolve().relative_to(Path(root).resolve()).parts[0]
    except ValueError:
        return
    plugin_dir = (Path(root) / plugin).resolve()
    for path, heading in entries:
        target = plugin_dir.joinpath(*path.split("/")).resolve()
        if plugin_dir not in target.parents or not target.is_file():
            findings.append(
                Finding(
                    "FAIL",
                    case,
                    case_covers.COVERS_FILE,
                    f'"{path}" names no file: plugins/{plugin}/{path} does not exist',
                )
            )
            continue
        if heading is None:
            continue
        try:
            text = target.read_text(encoding="utf-8")
        except OSError:
            text = ""
        names: frozenset[str] = case_covers.headings(text)
        if heading not in names:
            findings.append(
                Finding(
                    "FAIL",
                    case,
                    case_covers.COVERS_FILE,
                    f'"{path}#{heading}" names no heading of plugins/{plugin}/{path}',
                )
            )


def check_references(root, prompt_data: CasePromptData, graders, case, findings):
    for ref in case_skills.references(
        prompt_data.prompt, prompt_data.prompt_file, prompt_data.tag_sources, ()
    ):
        if ref.form != "literal":
            continue
        missing = missing_reference(root, ref.kind, ref.plugin, ref.name, ref.prefix)
        if not missing:
            continue
        if ref.source == "prompt":
            message = f"the prompt's leading /{ref.plugin}:{ref.name} names no skill: {missing} does not exist"
        else:
            message = f'tag "{ref.plugin}:{ref.name}" names no skill: {missing} does not exist'
        findings.append(Finding("FAIL", case, ref.file, message))
    for grader in graders:
        name = grader[0]
        for ref in case_skills.references("", prompt_data.prompt_file, (), (grader,)):
            if ref.form != "literal":
                continue
            missing = missing_reference(
                root, ref.kind, ref.plugin, ref.name, ref.prefix
            )
            if missing:
                findings.append(
                    Finding(
                        "FAIL",
                        case,
                        ref.file,
                        f'grader "{name}" input_match names {ref.plugin}:{ref.name}, but {missing} does not exist',
                    )
                )


def valid_look_at(value):
    if isinstance(value, dict):
        path = value.get("path")
        return value.get("source") == "file" and isinstance(path, str) and path != ""
    return value in LOOK_AT_NAMES


def valid_match(value):
    return isinstance(value, str) and (
        value in MATCH_NAMES or COUNT_MATCH.match(value) is not None
    )


def yaml_text(value):
    return value if isinstance(value, str) else json.dumps(value)


def _check_grader_keys(
    case: str, path: str, kind: str, options: dict[str, Any], findings: list[Any]
) -> None:
    allowed = GRADER_COMMON | GRADER_FIELDS[kind]
    findings.extend(
        Finding(
            "FAIL",
            case,
            path,
            f'unknown grader option "{key}" for type {kind}',
        )
        for key in sorted(options)
        if key not in allowed
    )
    findings.extend(
        Finding(
            "FAIL",
            case,
            path,
            f'grader type {kind} requires "{key}"',
        )
        for key in GRADER_REQUIRED[kind]
        if key not in options
    )


def check_grader(case, path, options, findings):
    kind = options.get("type")
    if kind not in GRADER_TYPES:
        findings.append(Finding("FAIL", case, path, TYPE_MESSAGE))
        return
    _check_grader_keys(case, path, kind, options, findings)
    if "weight" in options:
        weight = options["weight"]
        if not isinstance(weight, (int, float)) or isinstance(weight, bool):
            findings.append(
                Finding("FAIL", case, path, f'weight "{weight}" is not a number')
            )
        elif weight <= 0:
            findings.append(
                Finding("FAIL", case, path, f"weight {weight} is not positive")
            )
    if "arm" in options and options["arm"] not in ARMS:
        findings.append(
            Finding(
                "FAIL",
                case,
                path,
                'arm "{}" must be with-only or both'.format(options["arm"]),
            )
        )
    field = LOOK_AT_FIELD.get(kind)
    looks_at = options.get(field) if field else None
    if field and field in options and not valid_look_at(looks_at):
        findings.append(
            Finding(
                "FAIL",
                case,
                path,
                f'{field} "{looks_at}" is not a value `claude plugin eval` accepts ({LOOK_AT_MESSAGE})',
            )
        )
    if kind == "regex" and "match" in options and not valid_match(options["match"]):
        findings.append(
            Finding(
                "FAIL",
                case,
                path,
                'match "{}" is not a value `claude plugin eval` accepts ({})'.format(
                    yaml_text(options["match"]), MATCH_MESSAGE
                ),
            )
        )
    if looks_at == "files":
        findings.append(
            Finding(
                "WARN",
                case,
                path,
                "target: files reads the list of paths Claude created, not their "
                "contents; use { source: file, path: <p> } for contents",
            )
        )
    pattern = options.get("pattern")
    if kind == "regex" and isinstance(pattern, str) and "(?i)" in pattern:
        findings.append(
            Finding(
                "WARN",
                case,
                path,
                "inline (?i) is not supported by the grader's regex engine; put "
                "the flag in flags: i",
            )
        )


def check_grader_syntax(case, path, name, options, findings):
    """Python-only syntax in every pattern a grader hands to JavaScript."""
    kind = options.get("type")
    if kind == "regex":
        check_js_syntax(
            case,
            path,
            RegexField(
                name, "pattern", options.get("pattern"), options.get("flags") or ""
            ),
            findings,
        )
    elif kind == "tool_used":
        check_js_syntax(
            case,
            path,
            RegexField(name, "input_match", options.get("input_match")),
            findings,
        )
    elif kind == "tool_order":
        for side in ("before", "after"):
            spec = options.get(side)
            if isinstance(spec, dict):
                check_js_syntax(
                    case,
                    path,
                    RegexField(name, f"{side} input_match", spec.get("input_match")),
                    findings,
                )


def _collect_yaml_graders(case: str, yaml_data: Any, findings: list[Any]) -> list[Any]:
    graders: list[Any] = []
    listed = (yaml_data or {}).get("graders")
    if listed is None:
        return graders
    if not isinstance(listed, list):
        findings.append(Finding("FAIL", case, "case.yaml", "graders must be a list"))
        return graders
    for position, entry in enumerate(listed, start=1):
        if not isinstance(entry, dict):
            findings.append(
                Finding(
                    "FAIL",
                    case,
                    "case.yaml",
                    f"grader entry {position} is not a mapping",
                )
            )
            continue
        name = entry.get("name")
        if not name:
            findings.append(
                Finding(
                    "FAIL",
                    case,
                    "case.yaml",
                    f"grader entry {position} has no name",
                )
            )
            name = f"entry-{position}"
        graders.append((str(name), entry, "case.yaml"))
    return graders


def _read_grader_file(
    grader_dir: Path, filename: str, case: str, findings: list[Any]
) -> tuple[str, Any, str] | None:
    path = "graders/" + filename
    try:
        block, body = split_markdown(read_text(str(grader_dir / filename)))
    except ParseError as error:
        findings.append(unparsed(case, path, error))
        return None
    except OSError as error:
        findings.append(Finding("FAIL", case, path, f"could not read ({error})"))
        return None
    if block is None:
        findings.append(Finding("FAIL", case, path, TYPE_MESSAGE))
        return None
    try:
        options = parse_yaml(block)
    except ParseError as error:
        findings.append(unparsed(case, path, error))
        return None
    kind = options.get("type") if isinstance(options, dict) else None
    field = BODY_FIELD.get(kind) if isinstance(kind, str) else None
    if field and field not in options and body.strip():
        options[field] = body.strip()
    return (filename[:-3], options, path)


def collect_graders(case_dir, case, yaml_data, findings):
    graders = _collect_yaml_graders(case, yaml_data, findings)
    grader_dir = Path(case_dir) / "graders"
    if grader_dir.is_dir():
        for filename in sorted(p.name for p in grader_dir.iterdir()):
            if not filename.endswith(".md"):
                continue
            item = _read_grader_file(grader_dir, filename, case, findings)
            if item is not None:
                graders.append(item)
    return graders


def _scan_escape(
    pattern: str, index: int, strict_classes: bool, in_class: bool, add: Any
) -> int:
    following = pattern[index + 1 : index + 2]
    if following in PY_ONLY_ESCAPES and (strict_classes or not in_class):
        add("\\" + following)
    index += 2
    if following in "upP" and pattern[index : index + 1] == "{":
        close = pattern.find("}", index)
        index = len(pattern) if close == -1 else close + 1
    return index


def _scan_quantifier(pattern: str, index: int, add: Any) -> int:
    char = pattern[index]
    quantifier = None
    end = index + 1
    if char in "*+?":
        quantifier = char
    elif char == "{":
        match = BRACE_QUANTIFIER.match(pattern, index)
        if match:
            quantifier, end = match.group(0), match.end()
    if quantifier is not None and pattern[end : end + 1] == "+":
        add(f'possessive quantifier "{quantifier}+"')
        end += 1
    return end


def python_only_tokens(pattern, flags=""):
    """The Python-only regex tokens in `pattern`, in order and without repeats.

    Under the `u` or `v` flag JavaScript rejects `[\\A]` as an invalid escape, so
    a class escape is flagged there; without them it is a literal letter.
    """
    strict_classes = "u" in flags or "v" in flags
    tokens: list[str] = []

    def add(token):
        if token not in tokens:
            tokens.append(token)

    index, in_class = 0, False
    while index < len(pattern):
        char = pattern[index]
        if char == "\\":
            index = _scan_escape(pattern, index, strict_classes, in_class, add)
            continue
        if in_class:
            in_class = char != "]"
            index += 1
            continue
        if char == "[":
            in_class = True
            index += 1
            continue
        if char == "(":
            for opener, label in PY_ONLY_GROUPS:
                if pattern.startswith(opener, index):
                    add(label)
            index += 2 if pattern.startswith("(?", index) else 1
            continue
        index = _scan_quantifier(pattern, index, add)
    return tokens


def check_js_syntax(case, path, target: RegexField, findings):
    """FAIL each Python-only token a pattern uses: JavaScript rejects or misreads it."""
    if not isinstance(target.pattern, str):
        return
    flags = target.flags if isinstance(target.flags, str) else ""
    for token in python_only_tokens(target.pattern, flags):
        findings.append(
            Finding(
                "FAIL",
                case,
                path,
                f'grader "{target.name}" {target.field} uses Python-only syntax {token}; JavaScript, which '
                "runs it, rejects it or reads it differently",
            )
        )


def run_node_probe(jobs, engine="node"):
    """Run `jobs` through `engine`'s RegExp. Returns (results, None) or
    (None, reason), and (None, None) when the engine is not on PATH."""
    executable = shutil.which(engine)
    if executable is None:
        return None, None
    try:
        done = subprocess.run(  # noqa: S603  # trusted JS engine executable resolved via shutil.which
            [executable, "-e", NODE_PROBE],
            input=json.dumps(jobs),
            capture_output=True,
            text=True,
            encoding="utf-8",
            timeout=NODE_TIMEOUT_SECONDS,
        )
        if done.returncode != 0:
            return None, (
                done.stderr.strip().splitlines() or [f"exit {done.returncode}"]
            )[-1]
        results = json.loads(done.stdout)
    except (OSError, ValueError, subprocess.TimeoutExpired) as error:
        return None, str(error) or type(error).__name__
    if not isinstance(results, list) or len(results) != len(jobs):
        return None, "unexpected output"
    if not all(
        _probe_result_ok(job, result)
        for job, result in zip(jobs, results)  # noqa: B905  # Python 3.8 minimum (MIN_PYTHON)
    ):
        return None, "unexpected output"
    return results, None


def _probe_result_ok(job, result):
    if not isinstance(result, dict):
        return False
    if "error" in result:
        return True
    answers = result.get("answers")
    return (
        isinstance(answers, list)
        and len(answers) == len(job["answers"])
        and all(
            isinstance(seen, dict)
            and isinstance(seen.get("found"), bool)
            and _whole(seen.get("count"))
            for seen in answers
        )
    )


def _whole(value):
    return isinstance(value, int) and not isinstance(value, bool)


def _js_sample_entries(
    kind: str, options: dict[str, Any], data: dict[str, Any]
) -> list[Any]:
    entries: list[Any] = []
    for key in SAMPLE_KEYS:
        for number, item in enumerate(data.get(key) or [], start=1):
            answer = item["answer"]
            if answer_error(kind, answer):
                continue
            if kind == "tool_used":
                answer = [
                    call.get("input", {})
                    for call in answer
                    if call["tool"] == options.get("tool")
                ]
            entries.append((key, number, item, answer))
    return entries


def js_jobs(case, graders, samples):
    jobs = []
    for name, options, grader_path in graders:
        if not isinstance(options, dict):
            continue
        kind = options.get("type")
        if kind == "regex":
            pattern, flags = options.get("pattern"), options.get("flags") or ""
            mode = options.get("match", "contains")
            count = COUNT_MATCH.match(str(mode))
            if mode not in ("contains", "not_contains") and not count:
                continue
            bounds = None
        elif kind == "tool_used" and options.get("input_match"):
            pattern, flags, mode, count = options.get("input_match"), "", None, None
            low, high = options.get("min"), options.get("max")
            low = 1 if low is None else low
            if not _whole(low) or not (high is None or _whole(high)):
                continue
            bounds = (low, high)
        else:
            continue
        if not isinstance(pattern, str) or not isinstance(flags, str):
            continue
        entries: list[Any] = []
        sample_path = None
        if name in samples:
            sample_path, data = samples[name]
            entries = _js_sample_entries(kind, options, data)
        jobs.append(
            {
                "case": case,
                "name": name,
                "grader_path": grader_path,
                "sample_path": sample_path,
                "mode": mode,
                "count": count,
                "bounds": bounds,
                "entries": entries,
                "pattern": pattern,
                "flags": flags,
            }
        )
    return jobs


def run_js_jobs(jobs, engine="node"):
    if not jobs:
        return [], None
    return run_node_probe(
        [
            {
                "pattern": job["pattern"],
                "flags": job["flags"],
                "answers": [entry[3] for entry in job["entries"]],
            }
            for job in jobs
        ],
        engine,
    )


def js_passed(job, seen):
    if job["bounds"] is not None:
        low, high = job["bounds"]
        return seen["count"] >= low and (high is None or seen["count"] <= high)
    if job["count"]:
        return seen["count"] == int(job["count"].group(1))
    if job["mode"] == "contains":
        return seen["found"]
    return not seen["found"]


def judge_js_jobs(jobs, results, findings):
    for job, result in zip(jobs, results):  # noqa: B905  # Python 3.8 minimum (MIN_PYTHON)
        case, name = job["case"], job["name"]
        if "error" in result:
            findings.append(
                Finding(
                    "FAIL",
                    case,
                    job["grader_path"],
                    'grader "{}" pattern does not compile under JavaScript ({})'.format(
                        name, result["error"]
                    ),
                )
            )
            continue
        for (key, number, item, _), seen in zip(  # noqa: B905  # Python 3.8 minimum (MIN_PYTHON)
            job["entries"], result["answers"]
        ):
            if js_passed(job, seen) == (key == "pass"):
                continue
            verdict = "fails" if key == "pass" else "passes"
            findings.append(
                Finding(
                    "FAIL",
                    case,
                    job["sample_path"],
                    f'{sample_label(key, number, item)} {verdict} grader "{name}" under JavaScript ({seen["count"]} matches)',
                )
            )


def sample_label(key, number, item):
    label = f"must-{key} sample {number}"
    if item.get("why"):
        label += ' ("{}")'.format(item["why"])
    return label


def _counts(seen):
    return [(engine, each["count"]) for engine, each in seen.items()]


def judge_js_engines(jobs, runs, findings):
    for index, job in enumerate(jobs):
        case, name = job["case"], job["name"]
        graded = {}
        for engine, results in runs.items():
            result = results[index]
            if "error" not in result:
                graded[engine] = result["answers"]
                continue
            message = 'grader "%s" pattern does not compile under JavaScript (%s: %s)'
            findings.append(
                Finding(
                    "FAIL",
                    case,
                    job["grader_path"],
                    message % (name, engine, result["error"]),
                )
            )
        for position, (key, number, item, _) in enumerate(job["entries"]):
            seen = {engine: answers[position] for engine, answers in graded.items()}
            verdicts = {engine: js_passed(job, each) for engine, each in seen.items()}
            if len(set(verdicts.values())) > 1:
                message = '{}: JavaScript engines disagree on grader "{}": {}'.format(
                    sample_label(key, number, item),
                    name,
                    ", ".join(
                        f"{engine} {'passes' if verdicts[engine] else 'fails'} it ({count} matches)"
                        for engine, count in _counts(seen)
                    ),
                )
            elif seen and set(verdicts.values()) != {key == "pass"}:
                message = '{} {} grader "{}" under JavaScript ({})'.format(
                    sample_label(key, number, item),
                    "fails" if key == "pass" else "passes",
                    name,
                    ", ".join(
                        f"{engine}: {count} matches" for engine, count in _counts(seen)
                    ),
                )
            else:
                continue
            findings.append(Finding("FAIL", case, job["sample_path"], message))


def check_js_engine(jobs, findings):
    """Compile each regex grader and tool_used `input_match` with JavaScript's
    RegExp and grade its samples there, under node (V8) and bun
    (JavaScriptCore, the engine of the Bun-built `claude` binary that runs
    `claude plugin eval`), one process per engine for the whole suite. An
    engine not on PATH is skipped; with bun absent the findings are node's
    alone, worded as before."""
    runs = {}
    for engine in JS_ENGINES:
        results, problem = run_js_jobs(jobs, engine)
        if results is not None:
            runs[engine] = results
        elif problem:
            for case in dict.fromkeys(job["case"] for job in jobs):
                findings.append(
                    Finding(
                        "WARN",
                        case,
                        "graders/",
                        f"graders not checked under JavaScript: {engine} failed ({problem})",
                    )
                )
    if list(runs) == ["node"]:
        judge_js_jobs(jobs, runs["node"], findings)
    elif runs:
        judge_js_engines(jobs, runs, findings)


def js_regex(pattern, flags=""):
    if not isinstance(pattern, str) or not isinstance(flags, str):
        raise Unmirrored("pattern and flags must be strings")
    compiled_flags = 0
    for flag in flags:
        if flag in JS_FLAGS:
            compiled_flags |= JS_FLAGS[flag]
        elif flag not in NEUTRAL_FLAGS:
            raise Unmirrored(f"flag {flag} has no offline equivalent")
    source = JS_NAMED_GROUP.sub("(?P<", pattern)
    source = JS_NAMED_BACKREF.sub(r"(?P=\1)", source)
    try:
        return re.compile(source, compiled_flags)
    except re.error as error:
        raise Unmirrored(f"pattern does not compile offline ({error})") from error


def grade_regex(options, text):
    regex = js_regex(options.get("pattern"), options.get("flags") or "")
    mode = options.get("match", "contains")
    if mode in ("contains", "not_contains"):
        found = regex.search(text) is not None
        if mode == "contains":
            return found, "pattern found" if found else "pattern not found"
        return not found, "pattern found, expected absent" if found else "absent"
    count = COUNT_MATCH.match(str(mode))
    if not count:
        raise Unmirrored(f'match mode "{mode}"')
    found = sum(1 for _ in regex.finditer(text))
    return (
        found == int(count.group(1)),
        f"found {found} matches, expected {count.group(1)}",
    )


def call_matches(call, spec):
    if isinstance(spec, str):
        spec = {"tool": spec}
    if not isinstance(spec, dict):
        raise Unmirrored("a tool spec must be a name or a mapping")
    if call["tool"] != spec.get("tool"):
        return False
    if not spec.get("input_match"):
        return True
    text = json.dumps(call.get("input", {}), separators=(",", ":"), ensure_ascii=False)
    return js_regex(spec["input_match"]).search(text) is not None


def grade_tool_used(options, calls):
    spec = {"tool": options.get("tool"), "input_match": options.get("input_match")}
    count = sum(1 for call in calls if call_matches(call, spec))
    low = options.get("min")
    low = 1 if low is None else low
    high = options.get("max")
    for bound in (low, high):
        if bound is not None and (
            not isinstance(bound, int) or isinstance(bound, bool)
        ):
            raise Unmirrored("min and max must be whole numbers")
    passed = count >= low and (high is None or count <= high)
    upper = "unbounded" if high is None else high
    return passed, f"{spec['tool']} called {count}x, expected {low}..{upper}"


def grade_tool_order(options, calls):
    def first(spec):
        for index, call in enumerate(calls):
            if call_matches(call, spec):
                return index
        return -1

    before, after = first(options.get("before")), first(options.get("after"))
    if before == -1 or after == -1:
        missing = "before" if before == -1 else "after"
        return False, f'"{missing}" tool never called'
    return before < after, f"before@{before}, after@{after}"


def glob_regex(glob):
    """The binary's glob: anchored, `*` within a segment, `**/` any depth."""
    if not isinstance(glob, str):
        raise Unmirrored("path must be a string")
    out, index = "^", 0
    while index < len(glob):
        char = glob[index]
        if glob.startswith("**/", index):
            out, index = out + "(?:.*/)?", index + 3
            continue
        if glob.startswith("**", index):
            out, index = out + ".*", index + 2
            continue
        if char == "*":
            out += "[^/]*"
        elif char == "?":
            out += "."
        else:
            out += "\\" + char if char in GLOB_SPECIAL else char
        index += 1
    return re.compile(out + "$")


def grade_file_exists(options, paths):
    regex = glob_regex(options.get("path"))
    found = any(regex.search(path.strip()) for path in paths if path.strip())
    expected = options.get("exists", True)
    if not isinstance(expected, bool):
        raise Unmirrored("exists must be true or false")
    return found == expected, "{} {}".format(
        options.get("path"),
        "created" if found else "not created",
    )


GRADE = {
    "regex": grade_regex,
    "tool_used": grade_tool_used,
    "tool_order": grade_tool_order,
    "file_exists": grade_file_exists,
}


def answer_error(kind, answer):
    if kind == "regex":
        return None if isinstance(answer, str) else "a string"
    if kind == "file_exists":
        fits = isinstance(answer, list) and all(isinstance(p, str) for p in answer)
        return None if fits else "a list of created paths"
    fits = isinstance(answer, list) and all(
        isinstance(call, dict)
        and isinstance(call.get("tool"), str)
        and set(call) <= {"tool", "input"}
        for call in answer
    )
    return None if fits else 'a list of {"tool", "input"} calls'


def sample_shape_error(data):
    if not isinstance(data, dict):
        return "the file must hold a JSON object"
    for key in sorted(data):
        if key not in SAMPLE_KEYS:
            return f'unknown key "{key}"; use pass and fail'
        if not isinstance(data[key], list):
            return f"{key} must be a list"
        for number, item in enumerate(data[key], start=1):
            if (
                not isinstance(item, dict)
                or "answer" not in item
                or not set(item) <= {"answer", "why"}
            ):
                return f'{key} entry {number} must be {{"answer": ..., "why": ...}}'
    return None


def load_samples(case_dir, case, findings):
    directory = Path(case_dir) / SAMPLES_DIR
    loaded = {}
    if not directory.is_dir():
        return loaded
    for filename in sorted(p.name for p in directory.iterdir()):
        if not filename.endswith(".json"):
            continue
        path = SAMPLES_DIR + "/" + filename
        try:
            data = json.loads(read_text(str(directory / filename)))
            problem = sample_shape_error(data)
        except (OSError, ValueError) as error:
            problem = str(error)
        if problem:
            findings.append(
                Finding("FAIL", case, path, f"samples not parsed ({problem})")
            )
            continue
        loaded[filename[:-5]] = (path, data)
    return loaded


def run_samples(case, path, options, data, findings):
    kind = options["type"]
    for key in SAMPLE_KEYS:
        if not data.get(key):
            findings.append(
                Finding(
                    "WARN",
                    case,
                    path,
                    "no must-{} answers, so the check cannot catch a grader that "
                    "{} everything".format(
                        key, "rejects" if key == "pass" else "accepts"
                    ),
                )
            )
    for key in SAMPLE_KEYS:
        for number, item in enumerate(data.get(key) or [], start=1):
            label = f"must-{key} sample {number}"
            if item.get("why"):
                label += ' ("{}")'.format(item["why"])
            problem = answer_error(kind, item["answer"])
            if problem:
                findings.append(
                    Finding(
                        "FAIL",
                        case,
                        path,
                        f"{label}: answer must be {problem} for a {kind} grader",
                    )
                )
                continue
            try:
                passed, explanation = GRADE[kind](options, item["answer"])
            except Unmirrored as error:
                findings.append(
                    Finding("WARN", case, path, f"samples not checked: {error}")
                )
                return
            if passed != (key == "pass"):
                findings.append(
                    Finding(
                        "FAIL",
                        case,
                        path,
                        "{} {} the grader ({})".format(
                            label, "fails" if key == "pass" else "passes", explanation
                        ),
                    )
                )


def check_samples(case, graders, samples, findings):
    names = set()
    for name, options, grader_path in graders:
        names.add(name)
        if not isinstance(options, dict) or options.get("type") not in GRADER_TYPES:
            continue
        kind = options["type"]
        if name not in samples:
            if kind in DETERMINISTIC_TYPES:
                findings.append(
                    Finding(
                        "WARN",
                        case,
                        grader_path,
                        f"no sample answers; add {SAMPLES_DIR}/{name}.json with answers this "
                        "grader must pass and must reject",
                    )
                )
            continue
        path, data = samples[name]
        if kind in JUDGE_TYPES:
            count = sum(len(data.get(key) or []) for key in SAMPLE_KEYS)
            findings.append(
                Finding(
                    "WARN",
                    case,
                    path,
                    f"{count} sample answers need judge calibration; this check never "
                    "calls a model",
                )
            )
            continue
        run_samples(case, path, options, data, findings)
    for name in sorted(set(samples) - names):
        findings.append(
            Finding(
                "WARN",
                case,
                samples[name][0],
                f'no grader named "{name}" in this case, so these samples check nothing',
            )
        )


class _CaseState:
    def __init__(
        self,
        fields: dict[str, Any],
        identity: dict[str, Any],
        tag_sources: list[Any],
    ) -> None:
        self.fields = fields
        self.identity = identity
        self.tag_sources = tag_sources
        self.tags: Any = None
        self.prompt = ""
        self.yaml_data: Any = None
        self.prompt_fm: Any = None
        self.unread = False


def _load_case_yaml(
    case_dir: str, case: str, state: _CaseState, findings: list[Any]
) -> None:
    case_path = Path(case_dir)
    yaml_path = case_path / "case.yaml"
    if yaml_path.is_file():
        try:
            state.yaml_data = read_case_yaml(str(yaml_path))
        except ParseError as error:
            state.unread = True
            findings.append(unparsed(case, "case.yaml", error))
        except OSError as error:
            state.unread = True
            findings.append(
                Finding("FAIL", case, "case.yaml", f"could not read ({error})")
            )
        if isinstance(state.yaml_data, dict):
            _apply_case_yaml_fields(case_dir, case, state, findings)
    if not state.yaml_data:
        state.identity = {
            "schema_version": ("1.1", "case.yaml"),
            "name": (case_path.name, "case.yaml"),
        }


def _apply_case_yaml_fields(
    case_dir: str, case: str, state: _CaseState, findings: list[Any]
) -> None:
    yaml_data = state.yaml_data
    for key in ("schema_version", "name"):
        if key in yaml_data:
            state.identity[key] = (yaml_data[key], "case.yaml")
    if "runs" in yaml_data:
        state.fields["runs"] = (yaml_data["runs"], "case.yaml")
    state.tags = yaml_data.get("tags")
    if isinstance(state.tags, list):
        state.tag_sources.append((state.tags, "case.yaml"))
    context = yaml_data.get("context")
    if isinstance(context, dict):
        check_context_paths(case_dir, context, case, findings)
        check_history_chain(case_dir, case, context.get("history_file"), findings)
    execution = yaml_data.get("execution")
    if isinstance(execution, dict):
        if isinstance(execution.get("prompt"), str):
            state.prompt = execution["prompt"].strip()
        for key in EXECUTION_KEYS:
            if key in execution:
                state.fields[key] = (execution[key], "case.yaml")


def _apply_prompt_frontmatter(
    case: str, prompt_fm: dict[str, Any], state: _CaseState, findings: list[Any]
) -> None:
    for key in sorted(prompt_fm):
        if key in UNDOCUMENTED_PROMPT_KEYS:
            findings.append(
                Finding(
                    "WARN",
                    case,
                    "prompt.md",
                    f'frontmatter key "{key}" loads but is undocumented, so '
                    "it can change without notice",
                )
            )
        elif key not in PROMPT_KEYS:
            findings.append(
                Finding("FAIL", case, "prompt.md", f'unknown frontmatter key "{key}"')
            )
    for key in ("schema_version", "name"):
        if key in prompt_fm:
            state.identity[key] = (prompt_fm[key], "prompt.md")
    for key in ("runs", *EXECUTION_KEYS):
        if key in prompt_fm:
            state.fields[key] = (prompt_fm[key], "prompt.md")
    prompt_tags = prompt_fm.get("tags")
    if isinstance(prompt_tags, list):
        state.tag_sources.append((prompt_tags, "prompt.md"))
        state.tags = prompt_tags + (state.tags if isinstance(state.tags, list) else [])


def _load_prompt_md(
    case_dir: str, case: str, state: _CaseState, findings: list[Any]
) -> None:
    prompt_path = Path(case_dir) / "prompt.md"
    if not prompt_path.is_file():
        return
    block = None
    try:
        block, body = split_markdown(read_text(str(prompt_path)))
        state.prompt = body.strip() or state.prompt
    except ParseError as error:
        state.unread = True
        findings.append(unparsed(case, "prompt.md", error))
    except OSError as error:
        state.unread = True
        findings.append(Finding("FAIL", case, "prompt.md", f"could not read ({error})"))
    if block is None:
        return
    try:
        state.prompt_fm = parse_yaml(block)
    except ParseError as error:
        state.unread = True
        findings.append(unparsed(case, "prompt.md", error))
        state.prompt_fm = None
    if state.prompt_fm is not None:
        _apply_prompt_frontmatter(case, state.prompt_fm, state, findings)


def _validate_case_graders(
    case_dir: str, case: str, graders: list[Any], can_write: bool, suite: SuiteContext
) -> None:
    findings = suite.findings
    if not graders:
        findings.append(
            Finding(
                "FAIL",
                case,
                "graders/",
                "no grader defined; a case needs at least one",
            )
        )
    seen: dict[str, str] = {}
    file_exists_sites: list[str] = []
    kinds: list[Any] = []
    for name, options, path in graders:
        if name in seen:
            findings.append(
                Finding("FAIL", case, path, f'duplicate grader name "{name}"')
            )
        seen[name] = path
        if not isinstance(options, dict):
            findings.append(Finding("FAIL", case, path, TYPE_MESSAGE))
            continue
        check_grader(case, path, options, findings)
        check_grader_syntax(case, path, name, options, findings)
        kinds.append(options.get("type"))
        if options.get("type") == "file_exists":
            file_exists_sites.append(path)

    if not can_write:
        findings.extend(
            Finding(
                "WARN",
                case,
                path,
                "file_exists in a read-only case: only files created during "
                "the run count, and this case requests no write tool",
            )
            for path in file_exists_sites
        )

    samples = load_samples(case_dir, case, findings)
    check_samples(case, graders, samples, findings)
    suite.js_jobs.extend(js_jobs(case, graders, samples))

    if kinds and all(kind in JUDGE_TYPES for kind in kinds):
        findings.append(
            Finding(
                "WARN",
                case,
                "graders/",
                "every grader is a judge grader, the two types that cost money; "
                "pair one deterministic grader (regex, tool_used, tool_order, "
                "file_exists) with it",
            )
        )


def analyze_case(case_dir: str, case: str, suite: SuiteContext) -> None:
    findings = suite.findings
    eval_dir = suite.eval_dir
    plugin_root = str(Path(eval_dir).parent)
    state = _CaseState(fields={}, identity={}, tag_sources=[])
    _load_case_yaml(case_dir, case, state, findings)
    _load_prompt_md(case_dir, case, state, findings)

    prompt_file = (
        "prompt.md" if (Path(case_dir) / "prompt.md").is_file() else "case.yaml"
    )
    prompt_data = CasePromptData(
        state.prompt, prompt_file, state.tags, state.tag_sources
    )
    if not state.unread:
        check_identity(state.identity, state.prompt, prompt_file, case, findings)
    check_bounds(state.fields, case, findings)
    can_write = check_tools(state.fields, case, findings)
    if plugin_root is not None:
        check_skill_bash(plugin_root, state.fields, prompt_data, case, findings)
    plugins = case_plugins(state.yaml_data, state.prompt_fm)
    if suite.containment is not None and plugins is not None:
        value, path = plugins
        check_plugins(case_dir, suite, value, case, path)

    graders = collect_graders(case_dir, case, state.yaml_data, findings)
    check_covers(case_dir, eval_dir, suite.references, case, findings)
    if suite.references is not None:
        check_references(suite.references, prompt_data, graders, case, findings)
    _validate_case_graders(case_dir, case, graders, can_write, suite)


def validate(eval_dir):
    """Validate a whole suite. Returns the findings, sorted."""
    findings = []
    cases = discover_cases(eval_dir)
    if not cases:
        findings.append(
            Finding(
                "FAIL",
                "",
                eval_dir,
                "no eval cases found; a case is a directory holding prompt.md "
                "or case.yaml",
            )
        )
        return findings

    root = containment_root(eval_dir)
    references = plugins_root(eval_dir)
    jobs = []
    suite = SuiteContext(
        eval_dir=eval_dir,
        containment=root,
        references=references,
        findings=findings,
        js_jobs=jobs,
    )
    for case_dir in cases:
        case = Path(case_dir).relative_to(eval_dir).as_posix()
        analyze_case(case_dir, case, suite)
    check_js_engine(jobs, findings)

    findings.sort(key=Finding.sort_key)
    return findings


def main(argv=None):
    if sys.version_info < MIN_PYTHON:
        sys.stderr.write(
            f"error: validate-cases needs Python {MIN_PYTHON[0]}.{MIN_PYTHON[1]} or newer\n"
        )
        return 2
    parser = argparse.ArgumentParser(
        prog="validate-cases",
        description=__doc__,
        formatter_class=argparse.RawDescriptionHelpFormatter,
        add_help=True,
    )
    parser.add_argument("eval_dir", help="the eval directory holding the cases")
    parser.add_argument(
        "--json", action="store_true", help="print the findings as JSON"
    )
    args = parser.parse_args(argv)

    eval_path = Path(args.eval_dir).resolve()
    eval_dir = str(eval_path)
    if not eval_path.is_dir():
        sys.stderr.write(f"error: not a directory: {args.eval_dir}\n")
        return 2
    try:
        list(eval_path.iterdir())
    except OSError as error:
        sys.stderr.write(f"error: cannot read {args.eval_dir} ({error})\n")
        return 2

    findings = validate(eval_dir)
    if args.json:
        print(json.dumps([finding.as_dict() for finding in findings], indent=2))
    else:
        for finding in findings:
            print(finding.line())
    return 1 if any(finding.level == "FAIL" for finding in findings) else 0


if __name__ == "__main__":
    sys.exit(main())
