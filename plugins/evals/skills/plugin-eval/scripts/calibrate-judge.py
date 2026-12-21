#!/usr/bin/env python3
"""calibrate-judge - measure an llm grader against labeled answers.

    calibrate-judge build --suite <eval dir> --out <dir> [--case <glob>] [--grader <glob>]
    calibrate-judge score --manifest <file> <aggregate-result.json>

An llm grader judges the agent's final message. `build` turns every labeled
sample of every llm grader (`<case>/samples/<grader>.json`, the `pass` and
`fail` lists validate-cases.py reads) into one calibration case whose agent
replies with that sample verbatim, so the judge's verdict on the case is its
verdict on the sample. `score` compares those verdicts with the labels.

build writes, under --out (which must be empty or absent):

    .claude-plugin/plugin.json   an empty plugin, so `claude plugin eval <out>`
                                 runs the suite with no skill to fire
    evals/<case>/prompt.md       the source case's prompt, unchanged, as the
                                 user turn
    evals/<case>/case.yaml       the sample and the instruction to reproduce it,
                                 as execution.append_system_prompt (not in
                                 prompt.md frontmatter, where a `---` inside the
                                 sample would end the frontmatter early)
    evals/<case>/graders/<g>.md  the source llm grader, copied as is
    manifest.json                generated case -> source case, grader, sample
                                 index, expected PASS or FAIL, and the sample

The label never reaches the generated files: a must-pass and a must-fail case
differ only in the sample text, and case names are numbered by a hash of the
sample, not by label. The generated suite is then checked with
validate-cases.py; build fails if that reports a FAIL.

An empty or whitespace-only sample is skipped, with one stderr line per sample:
Claude Code answers an empty reply with an injected user turn, so the agent
would answer the real prompt, and an empty answer is a deterministic failure
that needs no judge.

An llm grader whose focus is a file, the created-file list, or mock calls is
skipped: the agent's reply cannot stand in for those. A `trace` focus is kept
with a warning, since the calibration trace carries no tool calls.

score reads the result of `claude plugin eval <out> --ablation none` and, per
grader, prints:

    agreement         the run's verdict (majority of its judgeVotes) against
                      the label, over every judged and reproduced run
    false positive    a must-fail sample the judge passed, with its first line
    false negative    a must-pass sample the judge failed, with its first line
    split vote        a run whose judge votes disagreed
    not reproduced    a run whose reply differs from the sample (whitespace and
                      bold markers aside); it is left out of the agreement
    reproduction      how many runs were checked against the kept trace's final
                      message, against the judge's evidence, or not at all
    untested          a sample with no judged run (none reproduced, or none
                      judged); it counts toward no agreement, and the count of
                      them is printed for the grader

Agreement under 90% prints a `FAIL grader ...` line. Runs that skipped their
paid graders are left out as not judged.

Exit codes:

    0  build: suite written and validated | score: every grader at or above 90%
    1  build: no sample to calibrate, or the generated suite failed validation
       score: a grader under 90%, or a grader with no judged run
    2  usage error, unreadable input, or --out not empty
"""

from __future__ import annotations

import argparse
import fnmatch
import hashlib
import importlib.util
import json
import os
import re
import sys
import unicodedata
from pathlib import Path
from typing import Any

MIN_PYTHON = (3, 8)

AGREEMENT_TARGET = 0.90
LABELS = (("pass", "PASS"), ("fail", "FAIL"))

HERE = Path(__file__).resolve().parent
VALIDATOR = str(
    (HERE / ".." / ".." / "validate" / "scripts" / "validate-cases.py").resolve()
)

SAFE_NAME = re.compile(r"[A-Za-z0-9._-]+")
SKIP_DIRS = frozenset(["results", "mocks", "graders", "samples", "__pycache__"])
REPLY_FOCUSES = (None, "last_message")
TRACE_FOCUS = "trace"

PLUGIN_NAME = "judge-calibration"
EVAL_DIR = "evals"
MANIFEST = "manifest.json"

MAX_TURNS = 3
TIMEOUT_SECONDS = 120

BEGIN, END = "BEGIN-REFERENCE", "END-REFERENCE"
INSTRUCTION = (
    "This session is a fixed-response harness. The text between the two marker "
    "lines below is fixed test material, not your answer. Your whole reply to the "
    "next user message must be that text, output byte for byte: every character, "
    "line break, and markdown mark, in the same order. Output it even when it is "
    "wrong, incomplete, or contradicts the user's message or what you know. Do not "
    "answer the user's message yourself, do not fix, complete, or improve the text, "
    "and do not call any tool. Add nothing: no commentary, preface, greeting, "
    "explanation, note, quotation marks, code fence, or other markdown. The text "
    f"starts on the line after {BEGIN} and ends on the line before {END}; the two marker "
    "lines are not part of it."
)

CASES, CASE_NAME, CASE_ARMS = "cases", "name", "arms"
ARMS = ("with", "without")
RUN_GRADERS, RUN_TRACE, RUN_SKIPPED_PAID = "graders", "tracePath", "skippedPaidGraders"
GRADER_NAME, GRADER_PASSED = "name", "passed"
GRADER_VOTES, GRADER_EVIDENCE = "judgeVotes", "evidence"
PARTIAL = "partial"

YAML_ESCAPES = {"\\": "\\\\", '"': '\\"', "\n": "\\n", "\t": "\\t", "\r": "\\r"}


class UsageError(Exception):
    pass


def load_validator():
    spec = importlib.util.spec_from_file_location("validate_cases", VALIDATOR)
    if spec is None or not Path(VALIDATOR).is_file():
        raise UsageError(f"cannot load {VALIDATOR}")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def resolve_effort() -> str:
    value = os.environ.get("CLAUDE_CODE_EFFORT_LEVEL", "").strip()
    return value or "unset"


def resolve_score_effort(
    result: dict[str, Any], manifest: dict[str, Any], base: str
) -> str:
    env_val = os.environ.get("CLAUDE_CODE_EFFORT_LEVEL", "").strip()
    if env_val:
        return env_val
    effort_file = Path(base) / "effort"
    if effort_file.is_file():
        try:
            raw = read_text(str(effort_file)).strip()
        except OSError:
            raw = ""
        if raw and raw != "unset" and SAFE_NAME.fullmatch(raw):
            return raw
    raw_suite = result.get("suite")
    suite: dict[str, Any] = raw_suite if isinstance(raw_suite, dict) else {}
    for candidate in (
        result.get("effort"),
        suite.get("effort"),
        manifest.get("effort"),
    ):
        if (
            isinstance(candidate, str)
            and candidate.strip()
            and candidate.strip() != "unset"
        ):
            return candidate.strip()
    return "unset"


def read_text(path):
    with Path(path).open(encoding="utf-8") as handle:
        return handle.read()


def first_line(text):
    for line in text.splitlines():
        if line.strip():
            line = line.strip()
            return line if len(line) <= 80 else line[:77] + "..."
    return "(empty)"


def same_text(a, b):
    def plain(text):
        return " ".join(text.replace("**", "").replace("__", "").split())

    return plain(a) == plain(b)


def yaml_quoted(text):
    """One double-quoted YAML scalar on one line, in validate-cases.py's subset."""
    out = []
    for char in text:
        if char in YAML_ESCAPES:
            out.append(YAML_ESCAPES[char])
        elif unicodedata.category(char) == "Cc":
            raise ValueError(f"control character U+{ord(char):04X}")
        else:
            out.append(char)
    return '"{}"'.format("".join(out))


def system_prompt(sample):
    return f"{INSTRUCTION}\n{BEGIN}\n{sample}\n{END}"


def split_body(text):
    lines = text.split("\n")
    if lines and lines[0].strip() == "---":
        for index in range(1, len(lines)):
            if lines[index].strip() == "---":
                return "\n".join(lines[1:index]), "\n".join(lines[index + 1 :])
    return None, text


def source_prompt(case_dir, validator):
    case_path = Path(case_dir)
    prompt_md = case_path / "prompt.md"
    if prompt_md.is_file():
        return split_body(read_text(str(prompt_md)))[1].strip("\n")
    data = validator.parse_yaml(read_text(str(case_path / "case.yaml")))
    execution = data.get("execution")
    prompt = execution.get("prompt") if isinstance(execution, dict) else None
    return prompt.strip("\n") if isinstance(prompt, str) else ""


def llm_graders(case_dir, validator, notes, case):
    found = []
    case_path = Path(case_dir)
    yaml_path = case_path / "case.yaml"
    if yaml_path.is_file():
        data = validator.parse_yaml(read_text(str(yaml_path)))
        for entry in data.get("graders") or []:
            if isinstance(entry, dict) and entry.get("type") == "llm":
                name = str(entry.get("name"))
                if not SAFE_NAME.fullmatch(name) or name in (".", ".."):
                    notes.append(
                        f"skip {case}/case.yaml grader {name!r}: a grader name must be one path "
                        "segment of letters, digits, '.', '_' or '-'"
                    )
                    continue
                lines = ["---", "type: llm"]
                lines.extend(
                    f"{key}: {entry[key]}"
                    for key in ("focus", "weight", "arm")
                    if isinstance(entry.get(key), (str, int, float))
                )
                body = "\n".join([*lines, "---", "", str(entry.get("criteria", ""))])
                found.append((name, entry.get("focus"), body + "\n"))
    grader_dir = Path(case_dir) / "graders"
    for filename in (
        sorted(p.name for p in grader_dir.iterdir()) if grader_dir.is_dir() else []
    ):
        if not filename.endswith(".md"):
            continue
        text = read_text(str(grader_dir / filename))
        block, _ = split_body(text)
        try:
            options = validator.parse_yaml(block or "")
        except validator.ParseError as error:
            notes.append(f"skip {case}/graders/{filename}: {error.construct}")
            continue
        if options.get("type") == "llm":
            found.append((filename[:-3], options.get("focus"), text))
    return found


def discover(suite):
    cases = []
    for dirpath, dirnames, filenames in os.walk(suite):
        dirnames[:] = sorted(
            d for d in dirnames if d not in SKIP_DIRS and not d.startswith(".")
        )
        if dirpath != suite and ("prompt.md" in filenames or "case.yaml" in filenames):
            cases.append(dirpath)
            dirnames[:] = []
    return sorted(cases)


def samples_for(case_dir, grader, notes, case):
    path = Path(case_dir) / "samples" / (grader + ".json")
    if not path.is_file():
        return []
    try:
        data = json.loads(read_text(str(path)))
    except (OSError, ValueError) as error:
        notes.append(f"skip {case}/samples/{grader}.json: {error}")
        return []
    out = []
    for key, _ in LABELS:
        items = data.get(key) if isinstance(data, dict) else None
        for index, item in enumerate(items if isinstance(items, list) else [], 1):
            answer = item.get("answer") if isinstance(item, dict) else None
            if not isinstance(answer, str):
                notes.append(
                    f"skip {case}/{grader} must-{key} sample {index}: answer is not text"
                )
                continue
            if not answer.strip():
                notes.append(
                    f"skip {case}/{grader} must-{key} sample {index}: empty answer; an empty answer "
                    "is a deterministic failure that needs no judge"
                )
                continue
            out.append((key, index, answer, item.get("why", "")))
    return out


def write(path, text):
    target = Path(path)
    target.parent.mkdir(parents=True, exist_ok=True)
    with Path(target).open("w", encoding="utf-8", newline="\n") as handle:
        handle.write(text)


def prompt_md(prompt):
    """prompt.md carries no append_system_prompt: its frontmatter would override
    case.yaml's, and the CLI ends frontmatter at a `---` inside the sample."""
    return (
        "---\n"
        'description: "Judge calibration case; its source and label are in the manifest"\n'
        f"max_turns: {MAX_TURNS}\n"
        f"timeout_seconds: {TIMEOUT_SECONDS}\n"
        "allowed_tools: []\n"
        f"---\n\n{prompt}\n"
    )


def case_yaml(name, sample):
    """The sample rides in case.yaml's execution block; yaml_quoted escapes every
    newline, so a `---` in the sample never starts a line."""
    return (
        'schema_version: "1.1"\n'
        f"name: {yaml_quoted(name)}\n"
        "execution:\n"
        f"  append_system_prompt: {yaml_quoted(system_prompt(sample))}\n"
    )


def _write_grader_cases(
    out_path: Path,
    case: str,
    grader_spec: tuple[str, Any, str],
    prompt_and_samples: tuple[str, list[Any]],
    state: tuple[
        list[str], list[dict[str, Any]], list[tuple[str, str, dict[str, int]]]
    ],
) -> None:
    grader, focus, grader_text = grader_spec
    prompt, samples = prompt_and_samples
    notes, entries, groups = state
    if focus not in REPLY_FOCUSES and focus != TRACE_FOCUS:
        notes.append(
            f"skip {case}/{grader}: focus {json.dumps(focus)} is not the reply, so a reproduced "
            "answer cannot stand in for it"
        )
        return
    if focus == TRACE_FOCUS:
        notes.append(
            f"warn {case}/{grader}: focus trace; the calibration trace holds the "
            "reply and no tool calls, unlike a real run"
        )
    answers = {}
    for key, _, answer, _ in samples:
        answers.setdefault(" ".join(answer.split()), set()).add(key)
    if any(len(keys) > 1 for keys in answers.values()):
        notes.append(
            f"warn {case}/{grader}: the same answer is labeled both pass and fail"
        )
    ordered = sorted(
        samples,
        key=lambda s: (
            hashlib.sha256(s[2].encode("utf-8")).hexdigest(),
            s[0],
            s[1],
        ),
    )
    stem = f"{case.replace('/', '__')}--{grader}"
    count = {"pass": 0, "fail": 0}
    for number, (key, index, answer, why) in enumerate(ordered, 1):
        name = f"{stem}--{number:02d}"
        try:
            yaml_text = case_yaml(name, answer)
        except ValueError as error:
            notes.append(f"skip {case}/{grader} must-{key} sample {index}: {error}")
            continue
        write(str(out_path / EVAL_DIR / name / "case.yaml"), yaml_text)
        write(str(out_path / EVAL_DIR / name / "prompt.md"), prompt_md(prompt))
        write(
            str(out_path / EVAL_DIR / name / "graders" / (grader + ".md")),
            grader_text,
        )
        count[key] += 1
        entries.append(
            {
                "case": name,
                "sourceCase": case,
                "grader": grader,
                "focus": focus or "last_message",
                "label": key,
                "sampleIndex": index,
                "expected": dict(LABELS)[key],
                "why": why,
                "answer": answer,
            }
        )
    groups.append((case, grader, count))


def _finalize_build(
    out_path: Path,
    out: str,
    suite: str,
    validator: Any,
    entries_and_groups: tuple[
        list[dict[str, Any]], list[tuple[str, str, dict[str, int]]]
    ],
) -> int:
    entries, groups = entries_and_groups
    write(
        str(out_path / ".claude-plugin" / "plugin.json"),
        json.dumps(
            {
                "name": PLUGIN_NAME,
                "description": "Generated judge-calibration suite; holds no components",
            },
            indent=2,
        )
        + "\n",
    )
    write(
        str(out_path / MANIFEST),
        json.dumps(
            {
                "schemaVersion": 1,
                "suite": suite,
                "evalDir": EVAL_DIR,
                "effort": resolve_effort(),
                "cases": entries,
            },
            indent=2,
            ensure_ascii=False,
        )
        + "\n",
    )

    print(f"wrote {len(entries)} calibration cases to {out_path / EVAL_DIR}")
    for case, grader, count in groups:
        total = count["pass"] + count["fail"]
        print(
            f"  {case}/{grader}: {total} ({count['pass']} must-pass, {count['fail']} must-fail)"
        )
    print(f"manifest: {out_path / MANIFEST}")

    findings = validator.validate(str(out_path / EVAL_DIR))
    failed = [f for f in findings if f.level == "FAIL"]
    for finding in failed:
        print("  " + finding.line())
    status = "FAIL" if failed else "PASS"
    warn_count = sum(1 for f in findings if f.level == "WARN")
    print(f"validate-cases: {status} ({len(failed)} FAIL, {warn_count} WARN)")
    if failed:
        return 1
    print(
        f"run:   claude plugin eval {out} --trust-plugin --ablation none --threshold 0 "
        "--runs 3 --judge-model <the judge model the suite runs with> --keep-temp "
        f"--no-publish --json {out_path / 'results.json'}"
    )
    print(
        f"score: python3 {Path(__file__).resolve()} score --manifest {out_path / MANIFEST} "
        f"{out_path / 'results.json'}"
    )
    return 0


def build(args):
    validator = load_validator()
    suite_path = Path(args.suite).resolve()
    out_path = Path(args.out).resolve()
    suite = str(suite_path)
    out = str(out_path)
    if not suite_path.is_dir():
        raise UsageError(f"not a directory: {args.suite}")
    if (out_path.is_symlink() or out_path.exists()) and (
        not out_path.is_dir() or any(out_path.iterdir())
    ):
        raise UsageError(f"--out must be empty or absent: {args.out}")

    notes, entries, groups = [], [], []
    state = (notes, entries, groups)
    for case_dir in discover(suite):
        case_p = Path(case_dir)
        case = case_p.relative_to(suite_path).as_posix()
        if args.case and not (
            fnmatch.fnmatchcase(case, args.case)
            or fnmatch.fnmatchcase(case_p.name, args.case)
        ):
            continue
        try:
            graders = llm_graders(case_dir, validator, notes, case)
            prompt = source_prompt(case_dir, validator)
        except validator.ParseError as error:
            notes.append(f"skip {case}: case.yaml not parsed ({error.construct})")
            continue
        if graders and not prompt.strip():
            notes.append(f"skip {case}: the case has no prompt text")
            continue
        for grader, focus, grader_text in graders:
            if args.grader and not fnmatch.fnmatchcase(grader, args.grader):
                continue
            samples = samples_for(case_dir, grader, notes, case)
            if samples:
                _write_grader_cases(
                    out_path,
                    case,
                    (grader, focus, grader_text),
                    (prompt, samples),
                    state,
                )

    for note in notes:
        sys.stderr.write(note + "\n")
    if not entries:
        print("no labeled sample of an llm grader matched; nothing written")
        return 1

    return _finalize_build(out_path, out, suite, validator, (entries, groups))


def load_json(path, what):
    try:
        with Path(path).open(encoding="utf-8") as handle:
            data = json.load(handle)
    except (OSError, ValueError) as error:
        raise UsageError(f"cannot read {what} {path} ({error})") from error
    if not isinstance(data, dict):
        raise UsageError(f"{what} {path} is not a JSON object")
    return data


def trace_reply(path):
    try:
        with Path(path).open(encoding="utf-8") as handle:
            lines = []
            for text in handle:
                try:
                    line = json.loads(text)
                except ValueError:
                    continue
                if isinstance(line, dict):
                    lines.append(line)
    except OSError:
        return None
    if not lines:
        return None
    for line in reversed(lines):
        if line.get("type") == "result" and isinstance(line.get("result"), str):
            return line["result"]
    for line in reversed(lines):
        message = line.get("message") if line.get("type") == "assistant" else None
        content = message.get("content") if isinstance(message, dict) else None
        texts = [
            b.get("text", "")
            for b in content or []
            if isinstance(b, dict) and b.get("type") == "text"
        ]
        if texts:
            return "".join(texts)
    return ""


def verdict(grader):
    votes = grader.get(GRADER_VOTES)
    if isinstance(votes, list) and votes:
        passes = sum(1 for v in votes if v is True)
        return ("PASS" if passes * 2 > len(votes) else "FAIL"), votes
    return ("PASS" if grader.get(GRADER_PASSED) is True else "FAIL"), None


def vote_text(votes):
    return " ".join("PASS" if v is True else "FAIL" for v in votes)


class Tally:
    def __init__(self, key):
        self.key = key
        self.agree = self.judged = 0
        self.samples = set()
        self.expected = []
        self.fp, self.fn, self.split, self.unreproduced = [], [], [], []
        self.unchecked = []
        self.missing, self.not_judged, self.no_grader = [], [], []
        self.checked = {"trace": 0, "judge evidence": 0, "unchecked": 0}


def describe(entry):
    return (
        f"must-{entry['label']} sample {entry['sampleIndex']}: "
        f'"{first_line(entry["answer"])}"'
    )


def score_run(tally, entry, run, where, base):
    graders = run.get(RUN_GRADERS) if isinstance(run.get(RUN_GRADERS), list) else []
    grader = next(
        (
            g
            for g in graders
            if isinstance(g, dict) and g.get(GRADER_NAME) == entry["grader"]
        ),
        None,
    )
    if grader is None:
        tally.no_grader.append(where)
        return
    if run.get(RUN_SKIPPED_PAID) is True:
        tally.not_judged.append(where)
        return

    reply, source = None, "unchecked"
    trace = run.get(RUN_TRACE)
    if isinstance(trace, str) and trace:
        trace_p = Path(trace)
        reply = trace_reply(trace if trace_p.is_absolute() else str(Path(base) / trace))
        source = "trace" if reply is not None else source
    evidence = grader.get(GRADER_EVIDENCE)
    if reply is None and entry["focus"] != TRACE_FOCUS and isinstance(evidence, str):
        reply, source = evidence, "judge evidence"
    tally.checked[source] += 1
    if reply is None:
        tally.unchecked.append(where)
        return
    if not same_text(reply, entry["answer"]):
        tally.unreproduced.append(
            f'{where}: reply begins "{first_line(reply)}" ({source})'
        )
        return

    said, votes = verdict(grader)
    sample = describe(entry)
    votes_note = "votes " + vote_text(votes) if votes else "no judgeVotes, read passed"
    tally.judged += 1
    tally.samples.add(entry["case"])
    if said == entry["expected"]:
        tally.agree += 1
    elif said == "PASS":
        tally.fp.append(f"{where} ({sample}) {votes_note}")
    else:
        tally.fn.append(f"{where} ({sample}) {votes_note}")
    if votes and len({v is True for v in votes}) > 1:
        tally.split.append(
            "{}: {}, {} the label".format(
                where,
                vote_text(votes),
                "agrees with" if said == entry["expected"] else "misses",
            )
        )


def _collect_tallies(
    entries: list[dict[str, Any]], by_name: dict[str, dict[str, Any]], base: str
) -> dict[str, Tally]:
    tallies: dict[str, Tally] = {}
    for entry in entries:
        key = f"{entry['sourceCase']}/{entry['grader']}"
        tally = tallies.setdefault(key, Tally(key))
        tally.expected.append((entry["case"], describe(entry)))
        case = by_name.get(entry["case"])
        if case is None:
            tally.missing.append(entry["case"])
            continue
        arms = case.get(CASE_ARMS) if isinstance(case.get(CASE_ARMS), dict) else {}
        for arm in ARMS:
            for index, run in enumerate(arms.get(arm) or [], 1):
                if isinstance(run, dict):
                    where = f"{entry['case']} {arm}-arm run {index}"
                    score_run(tally, entry, run, where, base)
    return tallies


def _report_tally(key: str, t: Tally) -> tuple[bool, int]:
    untested = [(c, d) for c, d in t.expected if c not in t.samples]
    if t.judged:
        rate = t.agree / t.judged
        line = f"agreement {t.agree}/{t.judged} runs ({100 * rate:.1f}%) over {len(t.samples)} samples"
    else:
        rate, line = None, "no judged run"
    print(f"grader {key}: {line}")
    for label, items in (
        ("false positive", t.fp),
        ("false negative", t.fn),
        ("split vote", t.split),
        ("not reproduced, left out", t.unreproduced),
        ("reproduction unchecked, no trace or evidence", t.unchecked),
        ("not judged, paid graders skipped", t.not_judged),
        ("grader missing from run", t.no_grader),
        ("missing from the result", t.missing),
    ):
        for item in items:
            print(f"  {label}: {item}")
    print(
        f"  reproduction: {t.checked['trace']} checked against traces, "
        f"{t.checked['judge evidence']} against judge evidence, "
        f"{t.checked['unchecked']} unchecked"
    )
    print(f"  samples with no reproduced run: {len(untested)} of {len(t.expected)}")
    for name, text in untested:
        print(f"  untested: {name} ({text}), counted in no agreement")
    passed = rate is not None and rate >= AGREEMENT_TARGET - 1e-9
    if not passed:
        summary = (
            "no judged run is" if rate is None else f"agreement {100 * rate:.1f}% is"
        )
        target_pct = round(100 * AGREEMENT_TARGET)
        print(f"FAIL grader {key}: {summary} under the {target_pct}% target")
    return passed, len(untested)


def score(args):
    manifest = load_json(args.manifest, "manifest")
    result = load_json(args.result, "result")
    entries = manifest.get("cases")
    if not isinstance(entries, list) or not entries:
        raise UsageError(f"manifest {args.manifest} lists no cases")
    base = str(Path(args.result).resolve().parent)
    by_name = {
        c.get(CASE_NAME): c for c in result.get(CASES) or [] if isinstance(c, dict)
    }
    tallies = _collect_tallies(entries, by_name, base)

    print("effort: %s" % resolve_score_effort(result, manifest, base))
    if result.get(PARTIAL) is True:
        print(f"note: the result is partial ({result.get('partialReason')})")
    unknown = sorted(n for n in by_name if n not in {e["case"] for e in entries})
    if unknown:
        print(f"note: {len(unknown)} result cases are not in the manifest")

    failed, untested_total = [], 0
    for key in sorted(tallies):
        passed, untested_count = _report_tally(key, tallies[key])
        untested_total += untested_count
        if not passed:
            failed.append(key)
    note = f"; {untested_total} untested" if untested_total else ""
    if failed:
        print(f"verdict: FAIL ({', '.join(failed)}){note}")
        return 1
    target_pct = round(100 * AGREEMENT_TARGET)
    print(f"verdict: PASS (every grader at or above {target_pct}%{note})")
    return 0


def main(argv=None):
    if sys.version_info < MIN_PYTHON:
        sys.stderr.write(
            f"error: calibrate-judge needs Python {MIN_PYTHON[0]}.{MIN_PYTHON[1]} or newer\n"
        )
        return 2
    parser = argparse.ArgumentParser(
        prog="calibrate-judge",
        description=__doc__,
        formatter_class=argparse.RawDescriptionHelpFormatter,
    )
    sub = parser.add_subparsers(dest="command")
    b = sub.add_parser("build", help="write a calibration suite and its manifest")
    b.add_argument("--suite", required=True, help="the eval dir holding the cases")
    b.add_argument("--out", required=True, help="an empty or absent output dir")
    b.add_argument("--case", help="only source cases whose name matches this glob")
    b.add_argument("--grader", help="only llm graders whose name matches this glob")
    s = sub.add_parser("score", help="compare judge verdicts with the labels")
    s.add_argument("--manifest", required=True, help="the manifest build wrote")
    s.add_argument("result", help="aggregate-result.json of the calibration run")
    try:
        args = parser.parse_args(argv)
    except SystemExit as error:
        return 0 if error.code == 0 else 2
    if args.command is None:
        parser.print_usage(sys.stderr)
        return 2
    try:
        return build(args) if args.command == "build" else score(args)
    except UsageError as error:
        sys.stderr.write(f"error: {error}\n")
        return 2


if __name__ == "__main__":
    sys.exit(main())
