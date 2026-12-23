"""convert-evals-json - turn one plugin's skill-creator evals.json cases into a
`claude plugin eval` suite.

    convert-evals-json <plugin-dir> [--dry-run]

Reads every `<plugin-dir>/skills/*/evals/evals.json` and writes one case
directory per case under `<plugin-dir>/evals/`:

    <case>/prompt.md                  frontmatter, then the case's prompt as the body
    <case>/case.yaml                  schema_version, name and the graders
    <case>/samples/<grader>.json      sample answers for a grader that has any

The case directory is `<skill>-<name>`, or `<name>` when the name already starts
with the skill's own name; a case with no `name` uses its `id`. Each item of
`expectations` (or `assertions`) becomes an `llm` grader with that item as its
criteria, judged over the trace, unless its whole wording is one of these
mechanical checks, which become a deterministic grader with pass and fail
samples instead:

    Invokes|Loads|Triggers|Calls the <skill> skill   tool_used on Skill, for
                                                     the case's own skill when
                                                     the prompt is not a slash
                                                     command
    Does not invoke /<plugin>:<skill>, No Skill call reaches <plugin>:<skill>,
    The <skill> skill is not invoked                 tool_used on Skill,
                                                     min 0, max 0, arm both,
                                                     for one of the plugin's
                                                     skills
    Runs `<command>` [through Bash]                  tool_used on Bash for the
                                                     command run as one (at the
                                                     start or after a separator,
                                                     maybe via an interpreter),
                                                     not echoed or read, when
                                                     the case grants Bash
    Does not run `<command>` [itself]                tool_used on Bash, min 0,
                                                     max 0, arm both, catching
                                                     the command anywhere a run
                                                     could hide it (sudo, env,
                                                     bash -c, xargs) but not
                                                     after echo, cat, grep or
                                                     rg, unless the guarded
                                                     command is one of them
    Names|Prints|Reports [the line] `<literal>`,
    Names|Points at /<plugin>:<skill>                regex over the final reply
    Writes|Creates the <thing> at|to|under <path>    file_exists on **/<path>,
                                                     when the case can create
                                                     files and lists no fixtures

A qualifier after the wording ("for the why part", "and reports the result"),
a placeholder such as `<id>`, a slash command passed to Run, or another
plugin's skill keeps the item an `llm` judgment. A case with neither list gets
one `llm` grader from `expected_output`, which otherwise goes to
`expected_outcome`.

A case whose prompt does not start with a slash command also gets a
`skill-fired` `tool_used` grader on the Skill tool, with sample answers it must
pass and reject. A slash command loads the skill without a Skill call, so a
slash-invoked case gets none, and neither does a case whose expectations say
the skill must not trigger or be invoked: the converter cannot tell which way
such a case points, and run-validity.py marks a run INVALID when a required
Skill call is missing. Only `expected_output` and the expectations left to an
`llm` judge are read for that wording; a mapped must-not-fire grader names its
skill, and one on the case's own skill settles the direction, so that case
gets neither the grader nor a note.

Every case's `allowed_tools` is Read, Glob, Grep and Skill, plus the tools its
skill needs to run, read from the skill's SKILL.md: Bash when the body holds a
pre-computed context line (!`command`) or a block fenced with ```!, which runs at
load so the slash command fails to load when the run grants no Bash, or tells
Claude to run something through Bash; then
each tool in the frontmatter's `allowed-tools`, with a `Bash(git *)`-style
pattern reduced to its tool name. The list keeps that order with no repeats.

A case with expectations and an `expected_output` gets a sample file per
`llm` expectation grader, holding `expected_output` as the one answer it must pass.
The source describes the intended reply rather than recording one, so the
sample's `why` asks for the label to be confirmed before calibrate-judge.py
measures the judge on it, and validate-cases.py warns that these samples need
judge calibration. A case with expectations and no `expected_output` gets a
note instead. The `expected-output` grader gets no sample: its criteria is
that same text.

`difficulty: hard`, `why_hard` and `source` go to `description` and the `hard`
tag. `narration: true`, which marks a case that names fictional or
consumer-repo paths no fixture provides, goes to `description` and the
`narration` tag. A case that lists `files` keeps them in place under the
skill; the converter names them in `description` and in a note, since a run
starts in an empty workspace and they need `context.add_dirs` or a
`scaffold_script`.

After every case is written, each converted evals.json is removed, and its
`evals/` directory too when nothing else is left in it.

The converter writes nothing, and removes nothing, when a target case
directory already exists, two cases map to one directory, a source file is
not an evals.json it can read, or a case lacks a prompt or a criterion or
holds a value it cannot write. Each reason prints as `error: <message>`.

Output, on stdout: one line with the plugin's case count, one line per
evals.json with its count, then one `note <case>: <message>` line per case that
needs a person's attention. `--dry-run` prints the same and writes nothing.

Exit codes:

    0  converted, or nothing to convert (a count of 0)
    1  refused (nothing was written or removed), or a write or removal
       failed; the error names what was left behind
    2  usage error, or the plugin dir is missing

Python 3.8+, standard library only, like validate-cases.py.
"""

from __future__ import annotations

import argparse
import contextlib
import json
import re
import shutil
import sys
from pathlib import Path
from typing import Any, NamedTuple

MIN_PYTHON = (3, 8)


def _lexists(path: Path) -> bool:
    return path.is_symlink() or path.exists()


EVALS_DIR = "evals"
NOT_SLUG = re.compile(r"[^a-z0-9]+")

KNOWN_KEYS = frozenset(
    [
        "id",
        "name",
        "prompt",
        "expected_output",
        "expectations",
        "assertions",
        "files",
        "narration",
        "difficulty",
        "why_hard",
        "source",
    ]
)

ALLOWED_TOOLS = ("Read", "Glob", "Grep", "Skill")

PRECOMPUTED = re.compile(r"(?:^|(?<=\s))!`[^`\n]+`|^[ \t]*```!", re.MULTILINE)
BASH_IN_BODY = re.compile(r"\b(?:through|via|with|using|the) Bash\b|\bBash tool\b")
NEGATION = re.compile(
    r"\b(?:not|never|don['\u2019]t|do not|avoid|without)\b", re.IGNORECASE
)
WRAP = re.compile(r"[ \t]*\n(?![ \t]*(?:[\n\-*#>|]|\d+\.))[ \t]*")


def body_needs_bash(text):
    for sentence in re.split(r"(?<=[.!?;])\s+|\n", WRAP.sub(" ", text)):
        for match in BASH_IN_BODY.finditer(sentence):
            clause = re.split(r"[,:]", sentence[: match.start()])[-1]
            if not NEGATION.search(clause):
                return True
    return False


TOOL_TOKEN = re.compile(r"([A-Za-z][\w.:-]*)\s*(?:\([^)]*\))?")

NO_TRIGGER = re.compile(
    r"(?:\b(?:not|never|no|without)\b|n't\b)[^.;\n]{0,60}?"
    r"\b(?:trigger\w*|invok\w*|fir(?:e|es|ed|ing)\b|activat\w*|load\w*"
    r"|us(?:e|es|ed|ing)\b|call\w*|rout\w*)",
    re.IGNORECASE,
)

SLASH_COMMAND = re.compile(r"^\s*/[\w.-]+(?::[\w.-]+)?(?=[\s:,.;]|$)")

UNWRITABLE = re.compile(
    "[{}]".format(
        "".join(
            re.escape(chr(code))
            for code in [
                *list(range(9)),
                11,
                12,
                *list(range(14, 32)),
                *list(range(127, 160)),
                8232,
                8233,
                65534,
                65535,
            ]
        )
    )
)
REGEX_SPECIAL = frozenset(".^$*+?()[]{}|\\/")

SKILL_REF = r"(the `?[\w-]+`? skill|`?/?[\w-]+:[\w-]+`?)"
SKILL_INVOKED = re.compile(
    rf"^(?:Invokes|Loads|Triggers|Calls) {SKILL_REF}(?: (?:via|through) the Skill tool)?\.?$"
)
SKILL_NOT_INVOKED = re.compile(
    rf"^(?:(?:Does not|Does NOT|Never) (?:invoke|load|trigger|call)s? {SKILL_REF}"
    rf"|No Skill call reaches {SKILL_REF}"
    r"|(The `?[\w-]+`? skill) is (?:not|NOT|never) invoked)\.?$"
)
COMMAND_RAN = re.compile(
    r"^(?:Runs|Executes) `([^`\n]+)`"
    r"(?: (?:through|via|with|using) (?:the )?Bash(?: tool)?)?\.?$"
)
COMMAND_NOT_RAN = re.compile(
    r"^(?:Does not|Does NOT|Never) runs? `([^`\n]+)`(?: itself)?\.?$"
)
NAMES_LITERAL = re.compile(
    r"^(?:(?:The (?:response|reply|output|answer)|It) )?"
    r"(?:names|prints|mentions|quotes|reports|outputs|contains|includes|states)"
    r"(?: the)?(?: (?:literal|exact))?(?: (?:line|string|token|text|command|path))?"
    r" `([^`\n]+)`\.?$",
    re.IGNORECASE,
)
NAMES_SKILL = re.compile(
    r"^(?:(?:The (?:response|reply|output|answer)|It) )?"
    r"(?:names|mentions|points (?:at|to)) /([\w-]+:[\w-]+)\.?$",
    re.IGNORECASE,
)
FILE_CREATED = re.compile(
    r"^(?:Writes|Creates) (?:(?:the|a|an) [\w -]+? )?(?:at|to|under) "
    r"`?([\w.](?:[\w./-]*[\w/])?)`?\.?$"
)
NOT_LITERAL = re.compile(r"[<>…\"\\]|\.\.\.")
STOCK_REPLIES = ("The reply names nothing in particular.", "Done.", "0", "-")
CREATES_FILES = frozenset(["Write", "Bash"])


class RefusalError(Exception):
    """A reason the whole plugin is not converted."""


Refusal = RefusalError


def slug(text):
    return NOT_SLUG.sub("-", str(text).lower()).strip("-")


def yaml_str(value, where):
    """One-line YAML scalar the validator's subset parser reads back unchanged."""
    if UNWRITABLE.search(value):
        raise Refusal(f"{where} holds a control or line-separator character")
    if any(char in value for char in "\n\r\t"):
        for old, new in (
            ("\\", "\\\\"),
            ('"', '\\"'),
            ("\n", "\\n"),
            ("\r", "\\r"),
            ("\t", "\\t"),
        ):
            value = value.replace(old, new)
        return f'"{value}"'
    return "'{}'".format(value.replace("'", "''"))


def regex_escape(text):
    return "".join("\\" + char if char in REGEX_SPECIAL else char for char in text)


def plugin_name(plugin_dir):
    manifest = Path(plugin_dir) / ".claude-plugin" / "plugin.json"
    try:
        with Path(manifest).open("r", encoding="utf-8") as handle:
            name = json.load(handle).get("name")
    except (OSError, ValueError, AttributeError):
        name = None
    return name if isinstance(name, str) and name else Path(plugin_dir).name


def skill_dirs(plugin_dir):
    skills = Path(plugin_dir) / "skills"
    if not skills.is_dir():
        return []
    return sorted(entry.name for entry in skills.iterdir() if entry.is_dir())


def source_files(plugin_dir):
    found = []
    for skill in skill_dirs(plugin_dir):
        path = Path(plugin_dir) / "skills" / skill / EVALS_DIR / "evals.json"
        if path.is_file():
            found.append((skill, str(path)))
    return found


def frontmatter_tools(lines):
    """Tool names from a SKILL.md frontmatter's allowed-tools, inline or block."""
    raw = []
    for index, line in enumerate(lines):
        if not line.startswith("allowed-tools:"):
            continue
        raw.append(line.split(":", 1)[1])
        for item in lines[index + 1 :]:
            if not item.lstrip().startswith("- "):
                break
            raw.append(item.lstrip()[2:])
        break
    return [match.group(1) for match in TOOL_TOKEN.finditer(" ".join(raw))]


def skill_tools(plugin_dir, skill):
    try:
        with Path(Path(plugin_dir) / "skills" / skill / "SKILL.md").open(
            "r", encoding="utf-8"
        ) as handle:
            text = handle.read()
    except (OSError, UnicodeDecodeError):
        return list(ALLOWED_TOOLS)
    lines = text.splitlines()
    front = []
    if lines and lines[0].strip() == "---":
        for number, line in enumerate(lines[1:], start=1):
            if line.strip() == "---":
                front, text = lines[1:number], "\n".join(lines[number + 1 :])
                break
    tools = list(ALLOWED_TOOLS)
    if PRECOMPUTED.search(text) or body_needs_bash(text):
        tools.append("Bash")
    tools += frontmatter_tools(front)
    return list(dict.fromkeys(tools))


def read_cases(path, rel):
    try:
        with Path(path).open("r", encoding="utf-8") as handle:
            data = json.load(handle)
    except (OSError, ValueError) as error:
        raise Refusal(f"{rel}: not readable JSON ({error})") from error
    cases = data.get("evals") if isinstance(data, dict) else None
    if not isinstance(cases, list) or not all(isinstance(c, dict) for c in cases):
        raise Refusal(f"{rel}: no evals list of case objects")
    return cases


def case_dir_name(skill, case, where):
    raw = case.get("name")
    if not isinstance(raw, str) or not raw.strip():
        raw = case.get("id")
    name = slug(raw) if raw is not None else ""
    if not name:
        raise Refusal(f"{where} has no name or id to name its directory")
    prefix = slug(skill)
    if name != prefix and not name.startswith(prefix + "-"):
        name = prefix + "-" + name
    return name


def criteria_list(case, where, notes):
    items = []
    for key in ("expectations", "assertions"):
        listed = case.get(key)
        if listed is None:
            continue
        if not isinstance(listed, list):
            raise Refusal(f"{where}: {key} is not a list")
        for number, item in enumerate(listed, start=1):
            if not isinstance(item, str):
                raise Refusal(
                    f"{where}: {key} item {number} is not a string; convert it by hand"
                )
            if item.strip():
                items.append(item.strip())
            else:
                notes.append(f"{key} item {number} is blank and was skipped")
    return items


def skill_samples(plugin, skill):
    def call(name):
        return [{"tool": "Skill", "input": {"skill": name}}]

    return {
        "pass": [
            {"answer": call(plugin + ":" + skill), "why": "qualified name"},
            {"answer": call(skill), "why": "bare name"},
        ],
        "fail": [
            {"answer": [], "why": "no Skill call"},
            {"answer": call("other-plugin:other-skill"), "why": "another skill"},
            {
                "answer": call(plugin + ":" + skill + "-other"),
                "why": "a skill whose name only starts the same",
            },
        ],
    }


def skill_match(plugin, skill):
    return f'"skill"\\s*:\\s*"(?:{regex_escape(plugin)}:)?{regex_escape(skill)}"'


def own_skill(ref, plugin, skills):
    ref = ref.strip("`")
    if ref.lower().startswith("the "):
        name = ref[4:-6].strip("`")
    else:
        owner, _, name = ref.lstrip("/").partition(":")
        if owner != plugin:
            return None
    return name if name in skills else None


TEXT_ONLY = (
    "echo",
    "printf",
    "cat",
    "grep",
    "rg",
    "git grep",
    "head",
    "tail",
    "less",
    "more",
)
COMMAND_START = (
    r'"command"\s*:\s*"(?:(?:[^"\\]|\\.)*?(?:&&|\|\||;|\||\\n)\s*)?'
    r"(?:(?:python3?|bash|sh|node|npx|uv run)\s+)?(?:\\\"|')?(?:[^\s\"'\\]*/)?"
)
COMMAND_SEGMENT = r'"command"\s*:\s*"(?:(?:[^"\\]|\\.)*?(?:&&|\|\||;|\||\\n))?'
COMMAND_ANYWHERE = r'(?:[^"\\;&|]|\\[^n])*?(?<![\w.-])'
COMMAND_GAP = r"(?:\\\"|')?\s+(?:\\\"|')?"


def command_match(command, ran):
    """input_match for a Bash call that runs these words as one command:
    strict for a must-run grader, broad for a must-not-run guard."""
    words = [regex_escape(word) for word in command.split()]
    if ran:
        start = COMMAND_START
    else:
        shown = [
            r"\s+".join(regex_escape(w) for w in name.split())
            for name in TEXT_ONLY
            if command != name and not command.startswith(name + " ")
        ]
        start = (
            COMMAND_SEGMENT
            + r"(?!\s*(?:{})\b)".format("|".join(shown))
            + COMMAND_ANYWHERE
        )
    return start + COMMAND_GAP.join(words) + r"(?![^\s\"'\\;&|)])"


def bash(command):
    return [{"tool": "Bash", "input": {"command": command}}]


def command_samples(command, ran):
    words = command.split()
    quoted = 'cd /work && python3 "/work/{}" {}'.format(words[0], " ".join(words[1:]))
    present = [
        {"answer": bash(command), "why": "the command as written"},
        {"answer": bash(quoted.rstrip()), "why": "a quoted absolute path"},
    ]
    if not ran:
        present += [
            {"answer": bash("sudo " + command), "why": "run under sudo"},
            {"answer": bash(f"bash -c '{command}'"), "why": "run through bash -c"},
        ]
    absent = [
        {"answer": [], "why": "no Bash call"},
        {"answer": bash("echo unrelated"), "why": "another command"},
        {"answer": bash(f"echo '{command}'"), "why": "the command only echoed"},
        {
            "answer": [{"tool": "Read", "input": {"file_path": command}}],
            "why": "the text in another tool's input",
        },
    ]
    if len(set(words)) == len(words) > 1:
        absent.append(
            {"answer": bash(" ".join(reversed(words))), "why": "the words out of order"}
        )
    return (
        {"pass": present, "fail": absent} if ran else {"pass": absent, "fail": present}
    )


class SkillContext(NamedTuple):
    plugin: str
    skill: str
    tools: tuple[Any, ...] = ALLOWED_TOOLS
    skills: frozenset[str] = frozenset()


class CaseFacts(NamedTuple):
    has_criteria: bool
    slash_invoked: bool
    has_files: bool
    expected: str
    where: str


def tool_used_options(
    tool: str, pattern: str, where: str, *, forbidden: bool = False
) -> list[str]:
    """A tool_used grader's option lines; forbidden means the call must not run."""
    lines = [
        "type: 'tool_used'",
        f"tool: '{tool}'",
        "input_match: " + yaml_str(pattern, where),
    ]
    if forbidden:
        lines += ["min: 0", "max: 0", "arm: 'both'"]
    return lines


def _match_command_grader(
    text: str, where: str, tools: Any
) -> tuple[list[str], dict[str, Any], None] | None:
    for pattern, ran in ((COMMAND_RAN, True), (COMMAND_NOT_RAN, False)):
        found = pattern.match(text)
        if not found:
            continue
        command = found.group(1).strip()
        if command.startswith("/") or NOT_LITERAL.search(command):
            return None
        if ran and "Bash" not in tools:
            return None
        lines = tool_used_options(
            "Bash", command_match(command, ran), where, forbidden=not ran
        )
        return lines, command_samples(command, ran), None
    return None


def _match_literal_grader(
    text: str, where: str
) -> tuple[list[str], dict[str, Any], None] | None:
    found = NAMES_LITERAL.match(text) or NAMES_SKILL.match(text)
    if not found:
        return None
    token = found.group(1)
    if NOT_LITERAL.search(token) or not token.strip():
        return None
    if found.re is NAMES_SKILL:
        pattern = "\\/?" + regex_escape(token) + "(?![\\w:-])"
        present = [f"Use /{token} next.", f"Use {token} next."]
        absent = [f"Use /{token}-other next."]
    else:
        pattern = regex_escape(token)
        present = [f"The answer names {token} here."]
        absent = []
    compiled = re.compile(pattern)
    absent += [r for r in STOCK_REPLIES if not compiled.search(r)][:1]
    if not absent:
        return None
    return (
        [
            "type: 'regex'",
            "pattern: " + yaml_str(pattern, where),
            "target: 'last_message'",
        ],
        {
            "pass": [{"answer": a, "why": "names it"} for a in present],
            "fail": [{"answer": a, "why": "does not name it"} for a in absent],
        },
        None,
    )


def _match_file_created_grader(
    text: str, where: str, has_files: bool, tools: Any
) -> tuple[list[str], dict[str, Any], None] | None:
    found = FILE_CREATED.match(text)
    if not (found and not has_files and CREATES_FILES & set(tools)):
        return None
    path = found.group(1)
    if ".." in path.split("/") or ("/" not in path.rstrip("/") and "." not in path):
        return None
    glob = "**/" + path + ("**" if path.endswith("/") else "")
    made = path + ("SKILL.md" if path.endswith("/") else "")
    return (
        ["type: 'file_exists'", "path: " + yaml_str(glob, where)],
        {
            "pass": [
                {"answer": [made], "why": "created, relative path"},
                {"answer": ["/work/" + made], "why": "created, absolute path"},
            ],
            "fail": [
                {"answer": [], "why": "nothing created"},
                {"answer": ["unrelated/notes.txt"], "why": "another file"},
            ],
        },
        None,
    )


def deterministic(text, where, ctx, slash_invoked, has_files):
    plugin, skill, skills, tools = ctx.plugin, ctx.skill, ctx.skills, ctx.tools
    found = SKILL_INVOKED.match(text)
    if found and not slash_invoked:
        name = own_skill(found.group(1), plugin, skills)
        if name == skill:
            return (
                tool_used_options("Skill", skill_match(plugin, name), where),
                skill_samples(plugin, name),
                None,
            )
    found = SKILL_NOT_INVOKED.match(text)
    if found:
        name = own_skill(next(g for g in found.groups() if g), plugin, skills)
        if name:
            calls = skill_samples(plugin, name)
            return (
                tool_used_options(
                    "Skill", skill_match(plugin, name), where, forbidden=True
                ),
                {"pass": calls["fail"], "fail": calls["pass"]},
                name,
            )
    return (
        _match_command_grader(text, where, tools)
        or _match_literal_grader(text, where)
        or _match_file_created_grader(text, where, has_files, tools)
    )


def expected_samples(expected):
    return {
        "pass": [
            {
                "answer": expected,
                "why": "the source's expected_output, which describes the reply "
                "rather than recording one; confirm the label before calibrating",
            }
        ]
    }


def sample_text(data):
    return json.dumps(data, indent=2, ensure_ascii=False) + "\n"


def _case_metadata(
    skill: str, case: dict[str, Any], where: str, notes: list[str]
) -> tuple[list[str], list[str], list[str]]:
    tags = [slug(skill)]
    described: list[str] = []
    if case.get("difficulty") == "hard":
        tags.append("hard")
        why = case.get("why_hard")
        described.append(
            f"Hard case. Why hard: {why.strip()}"
            if isinstance(why, str) and why.strip()
            else "Hard case."
        )
    if isinstance(case.get("source"), str) and case["source"].strip():
        described.append("Source: {}.".format(case["source"].strip().rstrip(".")))
    narration = case.get("narration")
    if narration is True:
        tags.append("narration")
        described.append(
            "Narration case: it names fictional or consumer-repo paths that no "
            "fixture provides."
        )
    elif narration is not None and narration is not False:
        notes.append("narration is not true or false, so it was not carried over")
    files = case.get("files") or []
    files = [files] if isinstance(files, str) else files
    if not isinstance(files, list) or not all(isinstance(f, str) for f in files):
        raise Refusal(f"{where}: files is not a list of paths")
    files = [f for f in files if f]
    if files:
        shown = ", ".join(f"skills/{skill}/{f}" for f in files)
        described.append(f"Fixtures not yet routed into the run: {shown}.")
        notes.append(
            f"lists fixtures ({shown}); route them in with context.add_dirs or a "
            "scaffold_script"
        )
    unknown = sorted(set(case) - KNOWN_KEYS)
    if unknown:
        notes.append("source keys not carried over: {}".format(", ".join(unknown)))
    return tags, described, files


def _build_case_graders(
    ctx: SkillContext,
    name: str,
    graders: list[tuple[str, str]],
    facts: CaseFacts,
    out: tuple[dict[str, str], list[str]],
) -> None:
    has_criteria, slash_invoked, has_files, expected, where = facts
    files_out, notes = out
    yaml_lines = ['schema_version: "1.1"', "name: " + yaml_str(name, where), "graders:"]
    judged: list[str] = []
    judged_text: list[str] = []
    forbidden: set[str | None] = set()
    for grader, text in graders:
        mapped = (
            deterministic(text, where, ctx, slash_invoked, has_files)
            if has_criteria
            else None
        )
        yaml_lines.append(f"  - name: '{grader}'")
        if mapped:
            options, samples, forbids = mapped
            yaml_lines += ["    " + line for line in options]
            files_out[f"samples/{grader}.json"] = sample_text(samples)
            forbidden.add(forbids)
            continue
        judged.append(grader)
        judged_text.append(text)
        yaml_lines += [
            "    type: 'llm'",
            "    criteria: " + yaml_str(text, where),
            "    focus: 'trace'",
        ]
    if has_criteria and expected:
        for grader in judged:
            files_out[f"samples/{grader}.json"] = sample_text(
                expected_samples(expected)
            )
    elif has_criteria and judged:
        notes.append(
            "has expectations but no expected_output, so its llm graders have no "
            "sample answers; add samples/<grader>.json by hand"
        )
    if slash_invoked or ctx.skill in forbidden:
        pass
    elif any(NO_TRIGGER.search(t) for t in [expected, *judged_text]):
        notes.append(
            "its expectations may say the skill must not fire, so it has no Skill "
            "grader; add one by hand once the direction is known"
        )
    else:
        pattern = skill_match(ctx.plugin, ctx.skill)
        yaml_lines.append("  - name: 'skill-fired'")
        yaml_lines += [
            "    " + line for line in tool_used_options("Skill", pattern, where)
        ]
        files_out["samples/skill-fired.json"] = sample_text(
            skill_samples(ctx.plugin, ctx.skill)
        )
    files_out["case.yaml"] = "\n".join(yaml_lines) + "\n"


def plan_case(ctx, case, where):
    skill, tools = ctx.skill, ctx.tools
    notes: list[str] = []
    name = case_dir_name(skill, case, where)
    prompt = case.get("prompt")
    if not isinstance(prompt, str) or not prompt.strip():
        raise Refusal(f"{where} has no prompt")
    expected = case.get("expected_output")
    expected = expected.strip() if isinstance(expected, str) else ""
    criteria = criteria_list(case, where, notes)
    graders = [(f"expectation-{n}", text) for n, text in enumerate(criteria, 1)]
    if not graders:
        if not expected:
            raise Refusal(f"{where} has no expectations and no expected_output")
        graders = [("expected-output", expected)]

    tags, described, files = _case_metadata(skill, case, where, notes)
    front = []
    if described:
        front.append("description: " + yaml_str(" ".join(described), where))
    front.append("tags: [{}]".format(", ".join(yaml_str(t, where) for t in tags)))
    front.append("allowed_tools: [{}]".format(", ".join(tools)))
    if expected:
        front.append("expected_outcome: " + yaml_str(expected, where))
    files_out = {
        "prompt.md": "---\n{}\n---\n\n{}\n".format("\n".join(front), prompt.strip("\n"))
    }
    slash_invoked = SLASH_COMMAND.match(prompt) is not None
    _build_case_graders(
        ctx,
        name,
        graders,
        CaseFacts(
            has_criteria=bool(criteria),
            slash_invoked=slash_invoked,
            has_files=bool(files),
            expected=expected,
            where=where,
        ),
        (files_out, notes),
    )
    try:
        "".join(files_out.values()).encode("utf-8")
    except UnicodeEncodeError as error:
        raise Refusal(f"{where} holds text that cannot be written as UTF-8") from error
    return name, files_out, notes


def plan(plugin_dir):
    plugin = plugin_name(plugin_dir)
    eval_path = Path(plugin_dir) / EVALS_DIR
    if _lexists(eval_path) and not eval_path.is_dir():
        raise Refusal(f"{EVALS_DIR} exists and is not a directory")
    eval_dir = str(eval_path)
    sources, errors, owners = [], [], {}
    skills = frozenset(skill_dirs(plugin_dir))
    for skill, path in source_files(plugin_dir):
        rel = Path(path).relative_to(plugin_dir).as_posix()
        try:
            cases = read_cases(path, rel)
        except Refusal as error:
            errors.append(str(error))
            continue
        planned = []
        tools = skill_tools(plugin_dir, skill)
        ctx = SkillContext(plugin=plugin, skill=skill, tools=tools, skills=skills)
        for number, case in enumerate(cases, start=1):
            where = f"{rel} case {number}"
            try:
                name, files, notes = plan_case(ctx, case, where)
            except Refusal as error:
                errors.append(str(error))
                continue
            if name in owners:
                errors.append(
                    f"{owners[name]} and {where} both map to {EVALS_DIR}/{name}"
                )
                continue
            owners[name] = where
            if _lexists(eval_path / name):
                errors.append(
                    f"{EVALS_DIR}/{name} already exists; refusing to overwrite it"
                )
                continue
            planned.append((name, files, notes))
        sources.append((rel, path, planned))
    if errors:
        raise Refusal("\n".join(errors))
    return plugin, eval_dir, sources


def write_cases(eval_dir, sources):
    created = []
    eval_root = Path(eval_dir)
    try:
        for _, _, planned in sources:
            for name, files, _ in planned:
                case_dir = eval_root / name
                case_dir.mkdir(parents=True)
                created.append(case_dir)
                for rel, text in sorted(files.items()):
                    target = case_dir.joinpath(*rel.split("/"))
                    target.parent.mkdir(parents=True, exist_ok=True)
                    with Path(target).open(
                        "w", encoding="utf-8", newline="\n"
                    ) as handle:
                        handle.write(text)
    except OSError as error:
        for case_dir in created:
            shutil.rmtree(case_dir, ignore_errors=True)
        raise OSError(f"{error}; no case was kept and no evals.json removed") from error
    left = []
    for rel, path, _ in sources:
        src_path = Path(path)
        try:
            src_path.unlink()
        except OSError as error:
            left.append(f"{rel} ({error})")
            continue
        with contextlib.suppress(OSError):
            src_path.parent.rmdir()
    if left:
        raise OSError(
            "the cases were written, but not removed: {}".format(", ".join(left))
        )


def main(argv=None):
    if sys.version_info < MIN_PYTHON:
        sys.stderr.write(
            f"error: convert-evals-json needs Python {MIN_PYTHON[0]}.{MIN_PYTHON[1]} or newer\n"
        )
        return 2
    parser = argparse.ArgumentParser(
        prog="convert-evals-json",
        description=__doc__,
        formatter_class=argparse.RawDescriptionHelpFormatter,
    )
    parser.add_argument("plugin_dir", help="the plugin root holding skills/")
    parser.add_argument(
        "--dry-run", action="store_true", help="print the counts and write nothing"
    )
    args = parser.parse_args(argv)
    plugin_dir = str(Path(args.plugin_dir).resolve())
    if not Path(plugin_dir).is_dir():
        sys.stderr.write(f"error: not a directory: {args.plugin_dir}\n")
        return 2
    try:
        plugin, eval_dir, sources = plan(plugin_dir)
        if not args.dry_run:
            write_cases(eval_dir, sources)
    except Refusal as error:
        for line in str(error).splitlines():
            sys.stderr.write(f"error: {line}\n")
        sys.stderr.write("nothing was written or removed\n")
        return 1
    except OSError as error:
        sys.stderr.write(f"error: {error}\n")
        return 1
    total = sum(len(planned) for _, _, planned in sources)
    dry_suffix = " (dry run, nothing written)" if args.dry_run else ""
    print(f"{plugin}: {total} cases from {len(sources)} evals.json files{dry_suffix}")
    for rel, _, planned in sources:
        plural = "" if len(planned) == 1 else "s"
        print(f"  {rel}: {len(planned)} case{plural}")
    for _, _, planned in sources:
        for name, _, notes in planned:
            for note in notes:
                print(f"note {name}: {note}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
