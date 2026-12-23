#!/usr/bin/env python3
"""run-validity - decide whether a `claude plugin eval` run's score may count.

    run-validity <aggregate-result.json> --runs N [--scaffolded] [--measured-fire CASE]...
                 [--own-copy-search-warns] [--count-unread-denials]

--runs is the run count the eval was invoked with (its --runs, else the case
default). --scaffolded records that the eval was invoked with --scaffold, which
the result file does not record. --measured-fire names a should-trigger case
whose firing is the quantity a comparison measures, such as the base side of a
change that makes a skill fire; the skill-fired check reports its misses as a
measured rate, as for an invocation probe, and every other check is unchanged.
--count-unread-denials applies reading-results.md "Counted denials": a run
whose remaining denials are all non-network calls no grader of its case reads
warns and stays in the score, each such call listed on the permission denials
line. --own-copy-search-warns is for the broken side of a negative control, whose
gutted skill searches its own plugin copy for the text it lost; without it such
a denial fails, since in a normal run it usually means the skill references a
file it cannot read. Reads the result file, each case's case.yaml,
and, where each run's tracePath resolves, the kept trace (`--keep-temp`). A
relative tracePath or suite root is read relative to the result file. Prints
one line per check, detail lines indented under it:

    complete          partial is false
    paid graders      no run skipped its paid graders
    run errors        no run errored, aborted, or ended its trace in an error; in
                      an invocation-probe case, a max-turns error in a run whose
                      trace holds a Skill call is a warning, since the graded
                      call already happened
    row count         every case holds N rows per arm; runsPerCase is ignored. A
                      case whose case.yaml sets context.history_file and whose
                      result records no without-arm key at all ran single-arm by
                      design (a path target runs it with-arm only): a warning
                      with no delta. An empty or short without-arm still fails
    scaffold          no case sets context.scaffold_script in its case.yaml,
                      or the pass ran with --scaffold (--scaffolded); without
                      it, both arms of such a case ran in an empty workspace.
                      A case.yaml that cannot be located, read or parsed,
                      including a suite root or case dir that does not exist,
                      is UNCHECKED; an existing case dir with no case.yaml has
                      no script
    traces            how many tracePaths resolve, and what that leaves unchecked
    session started   no run ended at 0 turns with no run error, no failed Bash
                      result reports the sandbox failing to start, and no run of 2
                      or more Bash calls had every one fail with no output; each
                      means the run measured a session that never ran, or ran with
                      no working shell. A failed call that printed output ran in a
                      working shell, whatever its exit code. A 0-turn run whose
                      trace holds assistant messages ran in a forked session (a
                      slash-invoked `context: fork` skill) and passes. Any run
                      fails whose failed Bash result reports a read-only file
                      system at a relative path or under the run's sandbox (its
                      workspace and TMPDIR), a relative path only when the call
                      does more than read (a grep of a saved tool result prints
                      the text it read)
    skill loaded      no run's skill load aborted on its pre-computed command:
                      `Shell command failed for pattern` or `Shell command
                      permission check failed for pattern` in a user line's
                      local-command-stderr (a slash-invoked skill), in the
                      result of a Skill call, or opening the last message (the
                      result line's text, else the last assistant text) of a
                      run at 0 turns. Such a run scored the model
                      without the skill, even when its Skill grader passed, so
                      it is a FAIL naming the case and run; in an
                      invocation-probe or --measured-fire case a failed Skill
                      call is still the call measured, so it is a warning. skill
                      fired notes how many fired runs failed to load
    plugins loaded    every suite.plugins plugin, named by its
                      .claude-plugin/plugin.json (else its directory), is in
                      each with-arm run's init plugins list with no
                      plugin_errors entry; a with-arm run that lacks one, or
                      reports a load error for one, ran without the plugin
                      under test and is a FAIL naming the plugin and the
                      error. A plugin inside a case's dir is that case's own
                      helper and is checked only in that case's runs. A
                      with-arm run with no trace, no init line or no
                      plugins list on it is a warning
    programs started  no failed tool result, and no Bash result, shows a
                      program failing to start: a mise shim error (`<name> is
                      not a valid shim`) in any run is a FAIL, and so is
                      `command not found` for an interpreter (node, npx,
                      python3, uv, bun, deno, ruby, perl and the like) that
                      the case's skill names, since the run could not execute
                      the skill's code. The case's skill is each skills/ dir
                      its Skill-requiring graders accept (all of them for a
                      grader with no input_match); it names a program its
                      files or the case's allowed_tools spell as a whole word,
                      and a skill that cannot be resolved names every
                      interpreter. An interpreter it does not name, and any
                      other `command not found`, is a warning. Each text counts
                      only where it opens an output line, as the shell or mise
                      prints it, so output quoting it does not. Each detail
                      names the run and every program that failed to start,
                      each with the first call that failed
    permission denials  no denied tool call in any trace; a denial is a warning
                      when that run scores the same as every denial-free run
                      of its case in the same arm (there must be one), since
                      it then left the score unchanged, or when every run of
                      its case in both arms was denied the same named call
                      other than Skill (tool and target) with no absolute path
                      at, under or above the plugin's directory, since the
                      environment then denied it with or without the plugin,
                      such as a user-scope read of ~/.claude. A denial of a
                      named call other than Skill aimed only under the run's
                      own plugin-data directory (<sandbox>/config/plugins/data,
                      CLAUDE_PLUGIN_DATA), which the sandbox denies to any
                      skill that persists state, is always a warning and is
                      set aside before the rules here judge the run's other
                      denials, so it never counts toward a FAIL (a compound
                      Bash call qualifies when one command names only paths
                      there and each other one is an echo with no redirect or
                      command substitution, or names only paths an allowed
                      Bash call of the run also named); so is, in a
                      without-arm run that finished, a named call other than
                      Skill aimed only under the run's own project memory
                      directory (<sandbox>/config/projects/<project>/memory),
                      which the sandbox denies and which that arm reaches for
                      when a case asks it to remember a correction; so is, in
                      a without-arm run that finished, a Read or Glob of its
                      own <sandbox>/config directory itself, or a Bash
                      command of ls, cat, head, tail, wc, grep, sed -n, find
                      with no -exec, -ok, -delete or -fprint-style action and
                      no primary naming another file (-newer, -samefile,
                      -files0-from and the like), stat, file, echo or true
                      joined by ;, &&, || or |, with no redirect but
                      2>/dev/null or 2>&1, reading only there (a relative
                      operand resolved against the init line's cwd, or a
                      leading cd); so is a Read,
                      Grep or Glob aimed only under the session's own
                      <sandbox>/config/projects/*/*/tool-results/, where Claude
                      Code persists a large tool result the session already
                      received, and a Bash pipeline of cat, head, wc, grep and
                      sed -n reading only there, with no redirect, other
                      operator or unquoted expansion, after any opening
                      NAME=value commands whose names it expands (a value
                      with a / must be a path there, any other a plain
                      literal), and one opening cd there; several such
                      pipelines may be joined by ; or &&; so are the same
                      reads aimed only at the session's own transcript,
                      <sandbox>/config/projects/<project>/<session_id>.jsonl
                      or its <session_id>/subagents/, the id from the
                      trace's init line, which a skill analyzing its own
                      session reads (a listing or glob of the projects tree,
                      or another session's file, still counts); with
                      --own-copy-search-warns, so is a Read, Grep or
                      Glob aimed only at or under the plugin copy the run's
                      init line lists as loaded (a suite.root or suite.plugins
                      path), in a run that finished, when no tool_used grader
                      of its case names that tool, such as the broken side of
                      a negative control searching for the text it lacks; a
                      Glob pattern that is rooted or holds `..` never
                      qualifies; so is, in a without-arm run that finished,
                      a search whose every term names only a suite.plugins
                      plugin, which that arm lacks by design: one find whose
                      only tests are -name, -iname, -path or -ipath (plus
                      their negations, -type, -maxdepth, -mindepth, -a and
                      -print, no -o), or one grep, egrep or fgrep with plain flags, either
                      piped only into head or tail with no file, a Grep
                      pattern, or a Glob whose
                      every segment but * and ** names it; a term matches
                      once its *, ., ^, $ and / ends are stripped, case
                      ignored (find / -ipath '*markdown-format*'); so is,
                      in a without-arm run that finished, a Grep or Glob
                      whose path is that run's own eval root (the sandbox
                      holding its out/trace.jsonl), a Glob pattern rooted
                      or holding `..` excepted, each such call named with
                      its tool, root and pattern on the verdict line. A
                      with-arm denied compound Bash call whose plugin part
                      a later Bash call in the same trace ran alone and was
                      not denied is set aside the same way:
                      split at ;, &&, || and
                      newlines, its assignment-only and cd commands dropped
                      and, after that part, ls, echo or cat (piped only into
                      head or tail), unless a word of the dropped command
                      holds a < or > anywhere, even quoted, other than 2>&1,
                      >&2, 2>&- or a /dev/null target; exactly one command
                      must remain, naming a path at or under the plugin's
                      directory, and the later call's words must equal it,
                      quotes removed and same-command variables resolved, a
                      word holding a glob, brace, tilde or $ compared with
                      its quoting. A command holding an unquoted &, ( or ),
                      or a $( or backtick outside single quotes anywhere,
                      never qualifies, nor does a part left holding an
                      unquoted glob, brace or tilde or an unresolved $. A
                      with-arm denied read-only Bash command
                      (bash_sequence_reads) aimed only under the plugin's
                      directory whose every read file path a later Read call
                      in the same trace succeeded on is set aside the same
                      way. A
                      denied named call other than Skill that a tool_used
                      grader of its case forbids with max 0, and no
                      input_match or one matching the call's compact JSON
                      input, is set aside the same way when that grader
                      failed in the run, unless it is a with-arm call naming
                      no absolute path or one at, under or above the
                      plugin's directory: the grader already scored the call
                      as the run's failure, such as a Write to a protected
                      .claude/ path. The run's score was
                      taken under such a denial, so compare it only with
                      runs denied the same way. Otherwise a
                      with-arm denial aimed at or under the plugin's
                      directory (suite.root or a
                      suite.plugins path), at a directory above it, or with
                      no absolute path or no known plugin directory, is
                      a FAIL; in an invocation-probe case a denial of a named
                      call other than Skill is a warning when it comes after
                      the graded Skill call, or the run is a should-not-fire
                      run that held while every denial-free run of its case
                      held; a should-fire miss with a denial takes the rules
                      above. In a with-arm run, a Bash tool result whose
                      sandbox report denies an outbound host (SANDBOX_VIOLATIONS)
                      is a denial too, its hosts named in the summary: in an
                      invocation-probe, control or no-network-tagged case it
                      is set aside as a warning, otherwise a FAIL. A
                      without-arm run's network denials are not read
    skill fired       every with-arm run of a should-trigger case fired the skill;
                      in an invocation-probe case, or one named by
                      --measured-fire, a miss is the trigger rate it measures,
                      reported per case and overall as a warning
    probe tools       no invocation-probe run's session could call Read, Glob,
                      Grep or Agent, which the emitted README removes with
                      --disallow-tools; one that could is a warning naming that
                      run line. A probe run whose init tools list cannot be read
                      is a warning; none readable is UNCHECKED
    models           the model and judge model, where the result or traces
                      carry them; runs that disagree are a FAIL
    judge votes       a split llm judge vote is a warning
    ceiling           a case whose without-arm is already 1.00 is a warning and
                      is left out of the delta

The last line is `verdict: VALID` or `verdict: INVALID` with its reasons. A
FAIL, or a check that could not run (UNCHECKED), makes the run INVALID; a WARN
does not. When permission denials is the only check that failed, every trace
was read, and each case it counted has a unique name of letters, digits, `.`,
`_` and `-`, the INVALID line ends ` case-scoped: <case> ...` after its closing
parenthesis: each run is its own session, so only those cases' scores are
void and every other case may be read (compare-verdict.mjs voids just those
cases). A permission-denials FAIL names the calls it counted, each its arm,
its tool and its target (a path, a command or the denied hosts; a Glob with a
path names its path and pattern), on one line
(with-arm Glob `<path> <pattern>`): the target
redacted by the plugin's vendored gitleaks redactor (scripts/redact.py), its
whitespace collapsed and cut to TARGET_CHARS, a call repeated across runs named
once per arm with its count, at most DENIED_SHOWN of them; with no redactor loaded, or
one failing closed, it names each arm and tool only. The line before it counts the runs that ran Bash, decides nothing,
and names no case, command or trace text, so it may be published:
`bash ran: with <a> of <b>, without <c> of <d>[, unknown <n>][, absent tool <m>]`.
A run ran Bash when a Bash call got a tool_result that is neither a permission
denial, a failed result reporting the sandbox failing to start, nor a failed
result reporting the session has no Bash tool. A run with no readable trace is
counted in its arm's total and as unknown. A run whose init tools list leaves
Bash out, with no Bash call but those that found no Bash tool, is left out of
its arm; an arm of only such runs is `<arm> n/a`, and a suite of them
`bash ran: n/a`. `absent tool <m>` counts, over every run, the Bash calls whose
result found no Bash tool; the permission denials check counts one only when the
result line's permission_denials lists it. A case's allowed_tools cannot grant Bash, so the init tools list is the
record read.

A should-trigger case has a `tool_used` grader on the Skill tool that requires a
call, with no input_match or one that matches the plugin's own skills; a required
call aimed only at another plugin's skill is scored as behavior. So is a required
call whose input match names another skill of the same plugin and not the skill
the prompt opens by slash-invoking (a dispatch), in a run whose init line lists
that skill and whose trace shows no failed pre-computed command; a run left with
only dispatch graders counts as fired when its row holds a result for every
required grader, and a dispatch result that is not true or false reads unfired. A
required call whose input match names only a skill missing from the plugin's
skills directory is scored the same way in such a run. In any other run it stays
in the check, and passing it does not show the plugin's skill fired: the run is
unfired unless the prompt slash-invokes no skill of the plugin and the trace
holds a Skill call to one of the plugin's skills that returned without an error.
That reading is off when the case also forbids a Skill call that could be to one
of the plugin's skills. The name is read after a "skill" key or before an "args" key
and may hold only literal names, (?:) groups, alternatives, ? and [^"]*; any
other pattern, one with the plugin's own name, and one with an alternative after
the name are read as the plugin's own. Calls are probed by full name, short name
and slash form, with no args, empty args and the slash command's own args, so a
dispatch grader bound to other args stays in the check. A case is a no-trigger control, and exempt, when its tags (prompt.md or
case.yaml) or description mark it one, or it has a max-0 Skill grader with no input_match (or one
aimed at the plugin's own skills) and no grader requiring a call. A case is an
invocation probe when its tags include `invocation-probe`, as
skill-quality's `measure-invocation.sh emit-plugin-eval` writes them.

Exit codes:

    0  VALID
    1  INVALID
    2  usage error, or the result file is missing, unreadable, or not JSON
"""

from __future__ import annotations

import argparse
import importlib.util
import json
import os
import posixpath
import re
import sys
from collections.abc import Sequence
from pathlib import Path
from typing import Any

MIN_PYTHON = (3, 8)
if sys.version_info < MIN_PYTHON:
    if __name__ == "__main__":
        sys.stderr.write(
            f"error: run-validity needs Python {MIN_PYTHON[0]}.{MIN_PYTHON[1]} or newer\n"
        )
        sys.exit(2)
    raise RuntimeError(
        f"run-validity needs Python {MIN_PYTHON[0]}.{MIN_PYTHON[1]} or newer"
    )

_HERE = Path(__file__).resolve().parent
_SIBLING_PREFIX = "_plugin_eval_run_validity_"
_SIBLING_NAMES = (
    "shell_words",
    "bash_reads",
    "bash_paths",
    "validity_case",
    "denial_sandbox",
    "denial_matchers",
    "denial_extract",
    "denial_report",
    "validity_denials",
    "model_id",
)


def _load_sibling(name: str) -> Any:
    key = _SIBLING_PREFIX + name
    if key in sys.modules:
        return sys.modules[key]
    path = _HERE / f"{name}.py"
    spec = importlib.util.spec_from_file_location(key, path)
    if spec is None or spec.loader is None:
        raise ImportError(f"cannot load sibling module {path}")
    module = importlib.util.module_from_spec(spec)
    sys.modules[key] = module
    try:
        spec.loader.exec_module(module)
    except BaseException:
        sys.modules.pop(key, None)
        raise
    return module


def _load_siblings() -> dict[str, Any]:
    missing = object()
    saved = {name: sys.modules.get(name, missing) for name in _SIBLING_NAMES}
    loaded: dict[str, Any] = {}
    try:
        for name in _SIBLING_NAMES:
            module = _load_sibling(name)
            loaded[name] = module
            sys.modules[name] = module
    finally:
        for name, previous in saved.items():
            if previous is missing:
                sys.modules.pop(name, None)
            else:
                sys.modules[name] = previous
    return loaded


_SIBLINGS = _load_siblings()
_shell_words = _SIBLINGS["shell_words"]
_bash_reads = _SIBLINGS["bash_reads"]
_bash_paths = _SIBLINGS["bash_paths"]
_validity_case = _SIBLINGS["validity_case"]
_model_id = _SIBLINGS["model_id"]
_denial_sandbox = _SIBLINGS["denial_sandbox"]
_denial_matchers = _SIBLINGS["denial_matchers"]
_denial_extract = _SIBLINGS["denial_extract"]
_denial_report = _SIBLINGS["denial_report"]
_validity_denials = _SIBLINGS["validity_denials"]

shell_tokens = _shell_words.shell_tokens
assignment = _shell_words.assignment
expand = _shell_words.expand
shell_words = _shell_words.shell_words
inline_assignments = _shell_words.inline_assignments
joined = _shell_words.joined

rooted = _bash_reads.rooted
plain = _bash_reads.plain
glob_root = _bash_reads.glob_root
only_reads = _bash_reads.only_reads
_bash_sequence_read_parts = _bash_reads.bash_sequence_read_parts
bash_sequence_reads = _bash_reads.bash_sequence_reads
bash_read_paths = _bash_reads.bash_read_paths
operand_path = _bash_reads.operand_path
find_read_paths = _bash_reads.find_read_paths
segment_read_paths = _bash_reads.segment_read_paths

bash_paths = _bash_paths.bash_paths
command_segments = _bash_paths.command_segments
writes_file = _bash_paths.writes_file
search_words = _bash_paths.search_words
find_terms = _bash_paths.find_terms
grep_terms = _bash_paths.grep_terms

as_list = _validity_case.as_list
as_dict = _validity_case.as_dict
is_number = _validity_case.is_number
plural = _validity_case.plural
read_text = _validity_case.read_text
_norm_path = _validity_case.norm_path
_normcase = _validity_case.normcase
_resolve_safe = _validity_case.resolve_safe
_inside_path = _validity_case.inside_path
_within_pair = _validity_case.within_pair
_relative_parts = _validity_case.relative_parts
under = _validity_case.under
trace_errored = _validity_case.trace_errored
is_denial = _validity_case.is_denial
init_line = _validity_case.init_line
result_text = _validity_case.result_text
frontmatter = _validity_case.frontmatter
top_level_fields = _validity_case.top_level_fields
grader_input_match = _validity_case.grader_input_match
targets_own_skills = _validity_case.targets_own_skills
aims_elsewhere = _validity_case.aims_elsewhere
skill_graders = _validity_case.skill_graders
prompt_fields = _validity_case.prompt_fields
is_probe = _validity_case.is_probe
is_no_network = _validity_case.is_no_network
is_control = _validity_case.is_control
graded_call_made = _validity_case.graded_call_made

DenialOptions = _validity_denials.DenialOptions
denials = _validity_denials.denials
network_denials = _validity_denials.network_denials
graded_call_at = _validity_denials.graded_call_at
same_as_clean = _validity_denials.same_as_clean
in_every_run = _validity_denials.in_every_run
sandbox_dir = _validity_denials.sandbox_dir
own_data_dir = _validity_denials.own_data_dir
in_tool_results = _validity_denials.in_tool_results
in_memory = _validity_denials.in_memory
in_own_transcript = _validity_denials.in_own_transcript
own_data_denial = _validity_denials.own_data_denial
own_memory_denial = _validity_denials.own_memory_denial
own_config_read_denial = _validity_denials.own_config_read_denial
own_data_compound = _validity_denials.own_data_compound
allowed_bash_paths = _validity_denials.allowed_bash_paths
own_results_denial = _validity_denials.own_results_denial
own_transcript_denial = _validity_denials.own_transcript_denial
own_copies = _validity_denials.own_copies
finished = _validity_denials.finished
graded_tools = _validity_denials.graded_tools
own_input = _validity_denials.own_input
own_copy_denial = _validity_denials.own_copy_denial
forbidden_denial = _validity_denials.forbidden_denial
grader_settings = _validity_denials.grader_settings
order_tools = _validity_denials.order_tools
reads_call = _validity_denials.reads_call
grader_reads = _validity_denials.grader_reads
input_matches = _validity_denials.input_matches
names_absent = _validity_denials.names_absent
absent_plugin_search = _validity_denials.absent_plugin_search
own_root_search = _validity_denials.own_root_search
plugin_part = _validity_denials.plugin_part
recovered_denial = _validity_denials.recovered_denial
read_recovered_denial = _validity_denials.read_recovered_denial
probe_denial = _validity_denials.probe_denial
probe_split = _validity_denials.probe_split
load_redactor = _validity_denials.load_redactor
named_calls = _validity_denials.named_calls
shown_text = _validity_denials.shown_text
root_searches = _validity_denials.root_searches
check_denials = _validity_denials.check_denials


def inside(path: str | None, roots: Sequence[str]) -> bool:
    return _validity_case.inside(path, roots, windows=os.sep == "\\")


CASE_SCOPE_NAME = re.compile(r"[A-Za-z0-9][A-Za-z0-9._-]{0,80}\Z")

FULL_SCORE = 1.0
ARMS = ("with", "without")
ONE_ARM_ABLATION = "none"

PARTIAL = "partial"
PARTIAL_REASON = "partialReason"
CLAUDE_VERSION = "claudeVersion"
SUITE = "suite"
SUITE_ROOT = "root"
SUITE_ABLATION = "ablation"
SUITE_PLUGINS, PLUGIN_PATH = "plugins", "path"
PLUGIN_MANIFEST = (".claude-plugin", "plugin.json")
MANIFEST_NAME = "name"
CASES = "cases"
CASE_NAME = "name"
CASE_DIR = "dir"
CASE_PROMPT = "prompt.md"
CASE_YAML = "case.yaml"
CASE_RUNS_STATED = "runsPerCase"
CASE_ARMS = "arms"
CASE_GRADER_DEFS = "graders"
GRADER_CONFIG = "config"
CONFIG_TOOL, CONFIG_MIN, CONFIG_MAX = "tool", "min", "max"
CONFIG_INPUT_MATCH = "input_match"
RUN_ERROR = "error"
RUN_ABORTED = "aborted"
RUN_SKIPPED_PAID = "skippedPaidGraders"
RUN_SCORE = "score"
RUN_TURNS = "turns"
RUN_TRACE = "tracePath"
RUN_GRADERS = "graders"
GRADER_NAME = "name"
GRADER_TYPE = "type"
GRADER_PASSED = "passed"
GRADER_VOTES = "judgeVotes"
MODEL_KEYS = ("model", "modelOverride")
JUDGE_MODEL_KEYS = ("judgeModel", "judge_model")

LINE_TYPE, LINE_SUBTYPE = "type", "subtype"
TRACE_INIT = ("system", "init")
TRACE_RESULT = "result"
TRACE_ASSISTANT = "assistant"
TRACE_RESULT_ERROR = "is_error"
TRACE_CWD = "cwd"
MESSAGE, CONTENT, BLOCK_TYPE = "message", "content", "type"
TOOL_USE, USE_ID, USE_NAME, USE_INPUT = "tool_use", "id", "name", "input"
TOOL_RESULT, RESULT_USE_ID, RESULT_ERROR = "tool_result", "tool_use_id", "is_error"
DENIAL_TEXT = "denied by your permission settings"
ABSENT_TOOL_TEXT = "No such tool available: Bash"
SHIM_ERROR = re.compile(
    r"^(?:\S*mise\S*\s+)?(?:\S*ERROR\S*\s+)?([^\s'\"`]+) is not a valid shim", re.M
)
NOT_FOUND = re.compile(
    r"^(?P<prefix>[^\s:]+)(?::\d+)?: (?:line \d+: )?"
    r"(?:(?P<bash>[^\s:'\"`]+): command not found|command not found: (?P<zsh>[^\s'\"`]+))",
    re.M,
)
RUN_SHELLS = frozenset(
    ["bash", "/bin/bash", "/usr/bin/bash", "zsh", "/bin/zsh", "/usr/bin/zsh", "(eval)"]
)
INTERPRETERS = frozenset(
    [
        "node",
        "nodejs",
        "npx",
        "npm",
        "python",
        "python3",
        "py",
        "uv",
        "uvx",
        "bun",
        "bunx",
        "deno",
        "ruby",
        "perl",
        "pwsh",
        "tsx",
    ]
)
ALLOWED_TOOLS_KEY = re.compile(r"^allowed_tools:(.*(?:\n[ \t]*-.*)*)", re.M)
SANDBOX_FAILURE_TEXT = "Sandbox is required but failed to initialize"
TRACE_USER = "user"
PRE_COMMAND_STDERR = "local-command-stderr"
PRE_COMMAND_FAILURE = re.compile(
    r"Shell command (?:permission check )?failed for pattern"
)
SLASH_LOAD_FAILED = "a slash-invoked skill's pre-computed command failed"
SKILL_CALL_LOAD_FAILED = "its Skill call returned a failed pre-computed command"
ABORTED_LOAD_FAILED = (
    "it took 0 turns and its last message is a failed pre-computed command"
)
_QUOTED = r"[\"'\u2018]([^\"'\u2019\n]+)[\"'\u2019]"
READ_ONLY_TARGET = re.compile(
    rf"(?:{_QUOTED}|(?<![^\s:])(?!(?-i:E[A-Z0-9]+):|errno:|error:)([^\s:\"'\u2018\u2019]+))"
    r":\s*read-only file system"
    rf"|read-only file system:\s*(?:{_QUOTED}|(\S+))"
    rf"|read-only file system,\s*\w+\s+{_QUOTED}",
    re.IGNORECASE,
)
SANDBOX_PROTECTED = tuple(
    tuple(p.split("/"))
    for p in [
        ".claude/settings.json",
        ".claude/settings.local.json",
        ".claude/skills",
        ".claude/agents",
        ".claude/commands",
        ".claude/hooks",
        ".claude/workflows",
        ".claude/scheduled_tasks.json",
        ".claude/.cc-writes",
        ".claude/launch.json",
        ".claude/loop.md",
        ".claude/output-styles",
        ".claude/routines",
        ".mcp.json",
        ".bashrc",
        ".bash_profile",
        ".profile",
        ".zshrc",
        ".zprofile",
        ".gitconfig",
        ".vscode",
        ".idea",
        ".git/hooks",
        ".git/config",
        ".git/config.lock",
        ".git/config.worktree",
        ".git/worktrees",
        ".git/remotes",
        ".git/branches",
        ".git/NOTES_MERGE_WORKTREE",
        ".git/objects/info/alternates",
        ".git/glab-cli",
    ]
)
MIN_BASH_CALLS = 2
STARTED_CAUSES = ZERO_TURNS, READ_ONLY_FS, SANDBOX_START, ALL_BASH_FAILED = (
    "0 turns",
    "read-only file system",
    "sandbox start",
    "all Bash calls failed",
)
EXIT_LINE = re.compile(r"\AExit code -?\d+\s*")
TARGET_KEYS = ("file_path", "path")
BASH_TOOL, BASH_COMMAND = "Bash", "command"
GLOB_TOOL, GLOB_PATTERN = "Glob", "pattern"
SKILL_TOOL = "Skill"
FIRE_GRADER_TYPE = "tool_used"
CONTROL_TAGS = ("control", "no-trigger", "negative-control")
CONTROL_DESCRIPTION = re.compile(
    r"\bno[- ]trigger\b|\bwithout invoking\b|\bmust not (?:fire|trigger|invoke)\b",
    re.IGNORECASE,
)
PROBE_TAG = "invocation-probe"
NO_NETWORK_TAG = "no-network"
MAX_TURNS_ERROR = re.compile(
    r"(?:exit \d+: )?Reached maximum number of turns \(\d+\)\.?"
)
TRACE_ERRORS = "errors"
TRACE_TOOLS = "tools"
TRACE_SKILLS = "skills"
CASE_PROMPT_TEXT = "promptMarkdown"
SLASH_SKILL = re.compile(r"\s*/([A-Za-z0-9][\w.-]*:[A-Za-z0-9][\w.-]*)(?=\s|$)")
_GAP = r"(?:\s|\\s[*+?]?)*"
_VALUE = r'((?:\(\?:|\[\^"\]\*|[\w:/|)?-])+)"(?![*+?{])'
KEYED_SKILL = re.compile(
    r'(?:\^|\\?\{|\(\?=|\.\*\??|\\s[*+?]?|\s)*"skill"'
    + _GAP
    + ":"
    + _GAP
    + '"'
    + _VALUE
)
UNKEYED_SKILL = re.compile(r"\^?" + _VALUE + _GAP + "," + _GAP + '"args"')
TRACE_PLUGINS, LOADED_NAME, LOADED_PATH = "plugins", "name", "path"
TRACE_PLUGIN_ERRORS = "plugin_errors"
ERROR_PLUGIN, ERROR_TYPE, ERROR_MESSAGE, ERROR_PATH = (
    "plugin",
    "type",
    "message",
    "path",
)
PROBE_REMOVED_TOOLS = ("Read", "Glob", "Grep", "Agent", "Task")

SCAFFOLD_SCRIPT, HISTORY_FILE = "scaffold_script", "history_file"
CONTEXT_BLOCK = re.compile(r"context:\s*(?:#.*)?")
CONTEXT_FLOW = re.compile(r"context:\s*\{(.*)\}\s*(?:#.*)?")
NO_VALUE = ("", "null", "~")

PASS, WARN, FAIL, UNCHECKED = "PASS", "WARN", "FAIL", "UNCHECKED"
RAN, NOT_RAN, UNKNOWN, EXEMPT = "ran", "not run", "unknown", "exempt"


def resolve(path, base):
    if not isinstance(path, str) or not path:
        return None
    return path if Path(path).is_absolute() else str(Path(base) / path)


def where(case, arm, index):
    return f"case {case.get(CASE_NAME)}, {arm}-arm run {index}"


class Run:
    def __init__(self, case, arm, index, row, base):
        self.case, self.arm, self.row = case, arm, row
        self.where = where(case, arm, index)
        self.trace_path = resolve(row.get(RUN_TRACE), base)
        self.trace = read_trace(self.trace_path) if self.trace_path else None


def read_trace(path):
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
            return lines or None
    except OSError:
        return None


def script_value(text):
    value = text.strip().strip("'\"")
    return None if value in NO_VALUE else value


def indent(line):
    return len(line) - len(line.lstrip())


def continues(lines, index):
    for line in lines[index + 1 :]:
        if line.strip() and not line.lstrip().startswith("#"):
            return indent(line) > indent(lines[index])
    return False


def scaffold_script(case, root):
    return context_value(case, root, SCAFFOLD_SCRIPT)


def _extract_context_key(lines, key):
    block_key = re.compile(rf"\s+{key}:\s*(.*?)\s*(?:#.*)?")
    flow_key = re.compile(rf"\b{key}:\s*([^,}}]*)")
    in_context = False
    for index, line in enumerate(lines):
        flow = CONTEXT_FLOW.fullmatch(line)
        if flow:
            found = flow_key.search(flow.group(1))
            if found:
                return True, script_value(found.group(1))
            in_context = False
        elif CONTEXT_BLOCK.fullmatch(line):
            in_context = True
        elif line[:1] not in ("", " ", "\t", "#"):
            in_context = False
        elif in_context:
            found = block_key.fullmatch(line)
            if found:
                value = script_value(found.group(1))
                if value is None and continues(lines, index):
                    break
                return True, value
    return False, None


def context_value(case, root, key):
    case_dir = case.get(CASE_DIR)
    if not root or not isinstance(case_dir, str) or not case_dir:
        return None, (
            "the result records no suite root or case dir, so its case.yaml"
            " cannot be located"
        )
    path = Path(root) / case_dir / CASE_YAML
    try:
        text = path.read_text(encoding="utf-8")
    except FileNotFoundError:
        if path.parent.is_dir():
            return None, None
        return None, f"case dir {path.parent} does not exist"
    except (OSError, ValueError) as error:
        return None, f"cannot read {path} ({error})"
    if not re.search(r"^[^#\n]*" + key, text, re.MULTILINE):
        return None, None
    matched, value = _extract_context_key(text.splitlines(), key)
    if matched:
        return value, None
    return None, f"{path} names {key} outside a context block this check reads"


def check_scaffold(cases, root, scaffolded):
    declared, unread = {}, []
    for case in cases:
        script, problem = scaffold_script(case, root)
        if problem:
            unread.append(f"case {case.get(CASE_NAME)}: {problem}")
        elif script:
            declared[str(case.get(CASE_NAME))] = script
    if declared and not scaffolded:
        return (
            FAIL,
            "{} set context.scaffold_script and --scaffolded is not passed, so both"
            " arms ran in an empty workspace; rerun with --scaffold, or pass"
            " --scaffolded if the eval had it".format(plural(len(declared), "case")),
            ["case {}: scaffold_script {}".format(*item) for item in declared.items()]
            + unread,
            "case {} never scaffolded: the pass records no --scaffold".format(
                ", ".join(declared)
            ),
        )
    if unread:
        return (
            UNCHECKED,
            "{} whose case.yaml could not be read".format(plural(len(unread), "case")),
            unread,
            "scaffold scripts unchecked in {}".format(plural(len(unread), "case")),
        )
    if declared:
        return (
            PASS,
            "{} set context.scaffold_script, and --scaffolded records the pass ran"
            " with --scaffold".format(plural(len(declared), "case")),
            [],
            None,
        )
    return PASS, "no case sets context.scaffold_script", [], None


def check_complete(result, runs):
    if not runs:
        return (
            FAIL,
            "the result holds no runs",
            [],
            "the result holds no runs, so nothing was measured",
        )
    if result.get(PARTIAL) is True:
        return (
            FAIL,
            f"partial is true ({result.get(PARTIAL_REASON)}): the suite did not finish",
            [],
            f"the run is partial ({result.get(PARTIAL_REASON)})",
        )
    return PASS, "partial is false", [], None


def check_paid(runs):
    hits = [r.where for r in runs if r.row.get(RUN_SKIPPED_PAID) is True]
    if hits:
        return (
            FAIL,
            "{} skipped paid graders".format(plural(len(hits), "run")),
            hits,
            (
                "{} skipped paid graders, which then score as failures".format(
                    plural(len(hits), "run")
                )
            ),
        )
    return PASS, "no run skipped its paid graders", [], None


def sandbox_failed(block):
    """True when a failed tool_result reports the shell sandbox failing to start;
    a call that succeeded and printed the text only quoted it."""
    return block.get(RESULT_ERROR) is True and SANDBOX_FAILURE_TEXT in json.dumps(
        block.get(CONTENT)
    )


def init_tools(run):
    tools = next(
        (
            line.get(TRACE_TOOLS)
            for line in run.trace or []
            if (line.get(LINE_TYPE), line.get(LINE_SUBTYPE)) == TRACE_INIT
        ),
        None,
    )
    return tools if isinstance(tools, list) else None


def tool_absent(block):
    """True when a failed tool_result reports the session has no Bash tool."""
    return block.get(RESULT_ERROR) is True and ABSENT_TOOL_TEXT in json.dumps(
        block.get(CONTENT)
    )


def bash_state(run):
    if run.trace is None:
        return UNKNOWN, 0
    bash, absent, ran = set(), set(), False
    for line in run.trace:
        for block in as_list(as_dict(line.get(MESSAGE)).get(CONTENT)):
            if block.get(BLOCK_TYPE) == TOOL_USE and block.get(USE_NAME) == BASH_TOOL:
                bash.add(block.get(USE_ID))
            elif (
                block.get(BLOCK_TYPE) == TOOL_RESULT
                and block.get(RESULT_USE_ID) in bash
            ):
                if tool_absent(block):
                    absent.add(block.get(RESULT_USE_ID))
                elif not is_denial(block) and not sandbox_failed(block):
                    ran = True
    if ran:
        return RAN, len(absent)
    tools = init_tools(run)
    offered = tools is None or BASH_TOOL in tools
    return (NOT_RAN if bash - absent or offered else EXEMPT), len(absent)


def bash_line(runs, arms):
    states = [(r.arm, *bash_state(r)) for r in runs if r.arm in arms]
    absent = sum(n for _, _, n in states)
    suffix = f", absent tool {absent}" if absent else ""
    parts = []
    for arm in arms:
        got = [s for a, s, _ in states if a == arm]
        counted = [s for s in got if s != EXEMPT]
        if got and not counted:
            parts.append(f"{arm} n/a")
        else:
            parts.append(f"{arm} {counted.count(RAN)} of {len(counted)}")
    if all(p.endswith(" n/a") for p in parts):
        return "bash ran: n/a" + suffix
    unknown = sum(1 for _, s, _ in states if s == UNKNOWN)
    return "bash ran: {}{}{}".format(
        ", ".join(parts),
        f", unknown {unknown}" if unknown else "",
        suffix,
    )


def has_output(content):
    if isinstance(content, list):
        return any(
            has_output(b)
            if isinstance(b, str)
            else b.get(BLOCK_TYPE) != "text" or has_output(b.get("text"))
            for b in content
            if isinstance(b, (str, dict))
        )
    return isinstance(content, str) and bool(EXIT_LINE.sub("", content.strip()))


def read_only_targets(content):
    if isinstance(content, list):
        return [
            p
            for b in content
            for p in read_only_targets(
                b if isinstance(b, str) else as_dict(b).get("text")
            )
        ]
    if not isinstance(content, str):
        return []
    return [
        next(g for g in m.groups() if g) for m in READ_ONLY_TARGET.finditer(content)
    ]


def in_run_sandbox(path, sandbox):
    """True when a path is relative, so under the run's cwd (its workspace), or
    under its sandbox, which holds the workspace and TMPDIR. A relative path after
    a cd elsewhere is misread as the workspace."""
    return not rooted(path) or (sandbox is not None and under(path, sandbox))


def run_workspace(run: Any, sandbox: str | None) -> str | None:
    """The run's workspace directory inside the sandbox: the init line's cwd
    when rooted under sandbox, else <sandbox>/home/cwd."""
    cwd = init_line(run).get(TRACE_CWD)
    if isinstance(cwd, str) and rooted(cwd) and (not sandbox or under(cwd, sandbox)):
        return posixpath.normpath(cwd)
    return str(Path(sandbox) / "home" / "cwd") if sandbox else None


def sandbox_protected(path: str, workspace: str | None = None) -> bool:
    """True when a path inside the workspace (relative, or rooted under
    workspace) is one SANDBOX_PROTECTED names or lies inside one: the shell
    sandbox write-protects those by design
    (https://code.claude.com/docs/en/sandbox-reference#configuration-files-that-sandboxed-writes-can-fail-on
    and the session's /sandbox Config tab Writes denied list;
    .claude/.cc-writes per https://github.com/anthropics/claude-code/issues/79945),
    so a read-only refusal there is the sandbox working."""
    if rooted(path):
        if not workspace or not under(path, workspace):
            return False
        try:
            rel = str(_resolve_safe(path).relative_to(_resolve_safe(workspace)))
        except ValueError:
            return False
    else:
        rel = path
    parts = tuple(posixpath.normpath(rel.replace(os.sep, "/")).split("/"))
    return any(parts[: len(p)] == p for p in SANDBOX_PROTECTED)


def shell_failure(run):
    """Why the run had no working shell, as (cause, reason), or None: a failed
    Bash result reporting a read-only file system in the run's workspace or
    TMPDIR, or the sandbox not starting, or every one of at least MIN_BASH_CALLS
    Bash calls failing with no output. A failed call that printed output ran, so the shell worked. A denied
    call never reached the shell, so it counts toward none; check_denials judges
    it. A relative read-only path in a call that only reads (only_reads), such
    as a grep of a saved tool result, is text it read; a path under the run's
    sandbox, fresh per run, is always this run's, as when Bash cannot write its
    cwd file to TMPDIR whatever the command. A workspace protected path
    (sandbox_protected, relative or under the run's workspace) is read-only in
    a writable workspace, so it counts toward none."""
    sandbox = sandbox_dir(run)
    workspace = run_workspace(run, sandbox)
    bash_ids, failed_ids, commands = set(), set(), {}
    for line in run.trace or []:
        for block in as_list(as_dict(line.get(MESSAGE)).get(CONTENT)):
            if block.get(BLOCK_TYPE) == TOOL_USE and block.get(USE_NAME) == BASH_TOOL:
                bash_ids.add(block.get(USE_ID))
                commands[block.get(USE_ID)] = as_dict(block.get(USE_INPUT)).get(
                    BASH_COMMAND
                )
            elif (
                block.get(BLOCK_TYPE) == TOOL_RESULT
                and block.get(RESULT_USE_ID) in bash_ids
            ):
                if is_denial(block):
                    bash_ids.discard(block.get(RESULT_USE_ID))
                    continue
                if block.get(RESULT_ERROR) is not True:
                    continue
                reads = only_reads(commands.get(block.get(RESULT_USE_ID)))
                if any(
                    in_run_sandbox(p, sandbox)
                    and (rooted(p) or not reads)
                    and not sandbox_protected(p, workspace)
                    for p in read_only_targets(block.get(CONTENT))
                ):
                    return (
                        READ_ONLY_FS,
                        "a Bash call hit a read-only file system in the run's"
                        " workspace or TMPDIR",
                    )
                if sandbox_failed(block):
                    return SANDBOX_START, "the shell sandbox failed to start"
                if not has_output(block.get(CONTENT)):
                    failed_ids.add(block.get(RESULT_USE_ID))
    if len(bash_ids) >= MIN_BASH_CALLS and failed_ids == bash_ids:
        return ALL_BASH_FAILED, f"all {len(bash_ids)} Bash calls failed"
    return None


def trace_errors(run):
    out = []
    for line in run.trace or []:
        if line.get(LINE_TYPE) == TRACE_RESULT and line.get(TRACE_RESULT_ERROR) is True:
            errors = line.get(TRACE_ERRORS)
            out.extend(
                e if isinstance(e, str) else json.dumps(e)
                for e in (errors if isinstance(errors, list) else [errors])
            )
    return out


def run_errors(r):
    """Each error of one run as (detail, error texts)."""
    errors = []
    if r.row.get(RUN_ERROR) is not None:
        text = str(r.row.get(RUN_ERROR))
        errors.append((f"{r.where}: error {text}", [text]))
    if r.row.get(RUN_ABORTED):
        errors.append((f"{r.where}: aborted {json.dumps(r.row.get(RUN_ABORTED))}", []))
    if trace_errored(r):
        errors.append(
            (
                f"{r.where}: its trace ends in an error ({r.trace_path})",
                trace_errors(r),
            )
        )
    return errors


def check_errors(runs, root):
    """Every run error FAILs, except in an invocation-probe case whose run hit
    its turn cap after a Skill call: the graded call happened, so it warns.
    Any other run that ended on its turn cap still FAILs, and the summary
    counts it as capped apart from other run errors."""
    details, failed, capped_runs = [], 0, 0
    for r in runs:
        errors = run_errors(r)
        capped = bool(errors) and is_probe(r.case, root) and graded_call_made(r, root)
        run_capped = False
        for detail, texts in errors:
            at_cap = bool(texts) and all(
                MAX_TURNS_ERROR.fullmatch(t.strip()) for t in texts
            )
            if capped and at_cap:
                details.append(
                    detail + "; an invocation probe capped after its Skill call"
                )
            else:
                if at_cap:
                    detail += "; capped at max turns"
                    run_capped = True
                details.append(detail)
                failed += 1
        capped_runs += run_capped
    if failed:
        count = plural(failed, "run error")
        summary = count
        if capped_runs:
            summary += f", {plural(capped_runs, 'run')} capped at max turns"
        return FAIL, summary, details, count
    if details:
        return (
            WARN,
            "{}, each an invocation probe hitting its turn cap after the Skill call".format(
                plural(len(details), "run error")
            ),
            details,
            "invocation probes capped at max turns after the Skill call",
        )
    return PASS, "no run errored or aborted", [], None


def assistant_messages(run):
    return sum(1 for line in run.trace or [] if line.get(LINE_TYPE) == TRACE_ASSISTANT)


def user_texts(line):
    """A user line's own text: its string content or its text blocks, never a
    tool_result, which may quote a file the session read."""
    if line.get(LINE_TYPE) != TRACE_USER:
        return []
    content = as_dict(line.get(MESSAGE)).get(CONTENT)
    if isinstance(content, str):
        return [content]
    return [
        b.get("text")
        for b in as_list(content)
        if b.get(BLOCK_TYPE) == "text" and isinstance(b.get("text"), str)
    ]


def last_message(run):
    """The run's final reply as last-messages.mjs reads it: the last result
    line's string result, else the last assistant line's text, else None."""
    trace = run.trace or []
    for line in reversed(trace):
        if line.get(LINE_TYPE) == TRACE_RESULT and isinstance(
            line.get(TRACE_RESULT), str
        ):
            return line[TRACE_RESULT]
    for line in reversed(trace):
        if line.get(LINE_TYPE) != TRACE_ASSISTANT:
            continue
        texts = [
            b.get("text")
            for b in as_list(as_dict(line.get(MESSAGE)).get(CONTENT))
            if b.get(BLOCK_TYPE) == "text" and isinstance(b.get("text"), str)
        ]
        if texts:
            return "\n".join(texts)
    return None


def load_failure(run):
    """Where the run's trace shows a skill's load aborted by its pre-computed
    command (SLASH_LOAD_FAILED, SKILL_CALL_LOAD_FAILED or ABORTED_LOAD_FAILED),
    or None. A tool_result answering any call but a Skill call only quotes the
    text, and so does the last message of a run that took a turn; a 0-turn
    run's last message is the abort itself only when it opens with the text."""
    skill_calls = set()
    for line in run.trace or []:
        if any(
            PRE_COMMAND_STDERR in text and PRE_COMMAND_FAILURE.search(text)
            for text in user_texts(line)
        ):
            return SLASH_LOAD_FAILED
        for block in as_list(as_dict(line.get(MESSAGE)).get(CONTENT)):
            if block.get(BLOCK_TYPE) == TOOL_USE and block.get(USE_NAME) == SKILL_TOOL:
                skill_calls.add(block.get(USE_ID))
            elif (
                block.get(BLOCK_TYPE) == TOOL_RESULT
                and block.get(RESULT_USE_ID) in skill_calls
                and PRE_COMMAND_FAILURE.search(json.dumps(block.get(CONTENT)))
            ):
                return SKILL_CALL_LOAD_FAILED
    if is_number(run.row.get(RUN_TURNS)) and run.row[RUN_TURNS] == 0:
        message = last_message(run)
        if message and PRE_COMMAND_FAILURE.match(message.lstrip()):
            return ABORTED_LOAD_FAILED
    return None


def check_loaded(runs, root, measured_fire=frozenset()):
    """A run whose skill load aborted on its pre-computed command scored the
    model without the skill, even when its Skill grader saw the call. In an
    invocation probe or a --measured-fire case a failed Skill call is still the
    call measured, so it warns there; a failed slash command made no call."""
    failed, measured = [], []
    for r in runs:
        reason = load_failure(r)
        if not reason:
            continue
        detail = f"{r.where}: {reason} ({r.trace_path})"
        if reason == SKILL_CALL_LOAD_FAILED and (
            is_probe(r.case, root) or r.case.get(CASE_NAME) in measured_fire
        ):
            measured.append(detail + "; the call it measures was made")
        else:
            failed.append((r, detail))
    if failed:
        cases = ", ".join(dict.fromkeys(str(r.case.get(CASE_NAME)) for r, _ in failed))
        count = plural(len(failed), "run")
        return (
            FAIL,
            f"the skill failed to load in {count}",
            [d for _, d in failed] + measured,
            f"the skill failed to load in {count}, its pre-computed command failed (case {cases})",
        )
    if measured:
        return (
            WARN,
            "the skill failed to load in {} of invocation-probe or measured cases".format(
                plural(len(measured), "run")
            ),
            measured,
            "skill failed to load in {} whose call is the measure".format(
                plural(len(measured), "run")
            ),
        )
    return PASS, "no trace shows a skill's pre-computed command failing", [], None


def check_started(runs):
    """A run at 0 turns that check_errors passes, or one whose trace shows the
    sandbox failing to start, scored a session that never ran or had no shell.
    A 0-turn run whose trace holds assistant messages ran in a forked session
    (a slash-invoked `context: fork` skill), which the turn count leaves out.
    A run whose skill failed to load is check_loaded's. The verdict reason
    counts each flagged run under one STARTED_CAUSES label, 0 turns first."""
    details, causes, forked = [], {}, []
    for r in runs:
        if (
            not load_failure(r)
            and is_number(r.row.get(RUN_TURNS))
            and r.row[RUN_TURNS] == 0
            and r.row.get(RUN_ERROR) is None
            and not r.row.get(RUN_ABORTED)
            and not trace_errored(r)
        ):
            messages = assistant_messages(r)
            if messages:
                forked.append(
                    "{}: 0 turns, and its trace holds {} ({})".format(
                        r.where, plural(messages, "assistant message"), r.trace_path
                    )
                )
            else:
                details.append(f"{r.where}: 0 turns and no run error")
                causes[r] = ZERO_TURNS
        shell = shell_failure(r)
        if shell:
            details.append(f"{r.where}: {shell[1]} ({r.trace_path})")
            causes.setdefault(r, shell[0])
    if details:
        count = plural(len(causes), "run")
        tally = ", ".join(
            f"{c} {list(causes.values()).count(c)}" for c in STARTED_CAUSES
        )
        return (
            FAIL,
            f"{count} never started or had no sandbox",
            details + forked,
            f"harness failure: {count} never started or had no sandbox ({tally}), so the score"
            " measures the harness, not the skill",
        )
    summary = "every run took a turn and no trace shows a sandbox failure"
    if forked:
        summary = (
            "every run ran and no trace shows a sandbox failure; {} at 0 turns ran"
            " in a forked session its trace holds".format(plural(len(forked), "run"))
        )
    return PASS, summary, forked, None


def suite_plugins(suite, base):
    plugins = []
    for plugin in as_list(suite.get(SUITE_PLUGINS)):
        path = resolve(plugin.get(PLUGIN_PATH), base)
        if not path:
            continue
        path, name = _norm_path(path), None
        try:
            with Path(path).joinpath(*PLUGIN_MANIFEST).open(encoding="utf-8") as handle:
                name = as_dict(json.load(handle)).get(MANIFEST_NAME)
        except (OSError, ValueError):
            pass
        if not isinstance(name, str) or not name:
            name = Path(path).name
        plugins.append((name, path))
    return plugins


def names_plugin(entry, name_key, path_key, plugin):
    name, path = plugin
    label, entry_path = entry.get(name_key), entry.get(path_key)
    return (
        isinstance(label, str) and (label == name or label.startswith(name + "@"))
    ) or (
        isinstance(entry_path, str)
        and bool(entry_path)
        and _norm_path(entry_path) == path
    )


def load_error(error):
    return "{}: {}".format(
        error.get(ERROR_TYPE) or "error",
        error.get(ERROR_MESSAGE) or "no message",
    )


def case_dir_of(run, root):
    case_dir = run.case.get(CASE_DIR)
    if not root or not isinstance(case_dir, str) or not case_dir:
        return None
    return _norm_path(str(Path(root) / case_dir))


def check_plugins_loaded(runs, plugins, root=None):
    if not plugins:
        return PASS, "no suite.plugins entry to check", [], None
    case_dirs = {d for d in (case_dir_of(r, root) for r in runs) if d}
    plugins = [
        (name, path, next((d for d in case_dirs if under(path, d)), None))
        for name, path in plugins
    ]
    details, failed, causes, unread = [], 0, set(), []
    for r in (r for r in runs if r.arm == "with"):
        init = init_line(r)
        if not isinstance(init.get(TRACE_PLUGINS), list):
            unread.append(r)
            continue
        loaded, errors = (
            as_list(init[TRACE_PLUGINS]),
            as_list(init.get(TRACE_PLUGIN_ERRORS)),
        )
        problems = []
        case_dir = case_dir_of(r, root)
        for plugin in [(n, p) for n, p, d in plugins if d is None or d == case_dir]:
            name = plugin[0]
            own = [
                e for e in errors if names_plugin(e, ERROR_PLUGIN, ERROR_PATH, plugin)
            ]
            for error in own:
                problems.append(f"plugin {name} failed to load: {load_error(error)}")
                causes.add("{} ({})".format(name, error.get(ERROR_TYPE) or "error"))
            if not any(
                names_plugin(p, LOADED_NAME, LOADED_PATH, plugin) for p in loaded
            ):
                others = [e for e in errors if e not in own]
                listed = "; ".join(
                    f"{e.get(ERROR_PLUGIN)} {load_error(e)}" for e in others
                )
                problems.append(
                    "plugin {} is not among the loaded plugins{}".format(
                        name, "; plugin_errors: " + listed if others else ""
                    )
                )
                if not own:
                    types = ", ".join(
                        "{} {}".format(
                            e.get(ERROR_PLUGIN), e.get(ERROR_TYPE) or "error"
                        )
                        for e in others
                    )
                    causes.add(
                        "{} (not loaded{})".format(
                            name, "; plugin_errors: " + types if others else ""
                        )
                    )
        if problems:
            failed += 1
            details += [f"{r.where}: {p} ({r.trace_path})" for p in problems]
    unread_details = [
        "{}: no init plugins list ({})".format(r.where, r.trace_path or "no trace")
        for r in unread
    ]
    if failed:
        count = plural(failed, "with-arm run")
        unread_note = (
            "; {} with no readable init plugins list".format(
                plural(len(unread), "with-arm run")
            )
            if unread
            else ""
        )
        return (
            FAIL,
            f"the plugin under test did not load in {count}{unread_note}",
            details + unread_details,
            "the plugin under test did not load in {}: {}".format(
                count, ", ".join(sorted(causes))
            ),
        )
    if unread:
        return (
            WARN,
            "{} with no readable init plugins list".format(
                plural(len(unread), "with-arm run")
            ),
            unread_details,
            "plugins loaded unread in {}".format(plural(len(unread), "run")),
        )
    names = ", ".join(dict.fromkeys(n for n, _, _ in plugins))
    return PASS, f"every with-arm run loaded {names}", [], None


def single_arm(case, root):
    """True when the result records no without-arm for the case at all and its
    case.yaml sets context.history_file: claude plugin eval runs such a case
    with-arm only from a path target, whatever --ablation says."""
    if "without" in as_dict(case.get(CASE_ARMS)):
        return False
    return context_value(case, root, HISTORY_FILE)[0] is not None


def check_rows(cases, runs_wanted, arms, root):
    details, per_case, one_arm = [], set(), []
    for case in cases:
        for arm in arms:
            if arm == "without" and single_arm(case, root):
                one_arm.append(case.get(CASE_NAME))
                continue
            count = len(as_list(as_dict(case.get(CASE_ARMS)).get(arm)))
            if count != runs_wanted:
                details.append(
                    f"case {case.get(CASE_NAME)}, {arm}-arm: {plural(count, 'row')}, --runs asked for {runs_wanted}"
                )
        per_case.add(case.get(CASE_RUNS_STATED))
    ignored = ""
    stated = [v for v in per_case if v is not None]
    if any(v != runs_wanted for v in stated):
        ignored = "; runsPerCase reads {} and is not used".format(
            ", ".join(str(v) for v in sorted(stated, key=str))
        )
    if one_arm:
        ignored += (
            "; single-arm by design (context.history_file, no without-arm recorded),"
            " so no delta: {}".format(", ".join(one_arm))
        )
    if details:
        return (
            FAIL,
            "{} off the requested count{}".format(plural(len(details), "arm"), ignored),
            details,
            f"{plural(len(details), 'arm')} hold a row count other than --runs {runs_wanted}",
        )
    if one_arm:
        return (
            WARN,
            f"{plural(runs_wanted, 'row')} per arm as --runs {runs_wanted} asked{ignored}",
            [],
            "{} single-arm by design, with no delta".format(
                plural(len(one_arm), "case")
            ),
        )
    return (
        PASS,
        f"{plural(runs_wanted, 'row')} per arm in every case, as --runs {runs_wanted} asked{ignored}",
        [],
        None,
    )


def start_failures(run):
    """Each (program, failure, fatal, call, typed) the run's trace shows, read
    from every failed tool_result and every Bash result that is not a denial. A
    shim error is fatal, and so is command not found for an interpreter; call is
    the Bash command, or the name of another tool; typed is true for a command
    not found the run's own shell printed, false for one a script printed."""
    calls, found = {}, []
    for line in run.trace or []:
        for block in as_list(as_dict(line.get(MESSAGE)).get(CONTENT)):
            if block.get(BLOCK_TYPE) == TOOL_USE:
                calls[block.get(USE_ID)] = block
                continue
            if block.get(BLOCK_TYPE) != TOOL_RESULT or is_denial(block):
                continue
            use = as_dict(calls.get(block.get(RESULT_USE_ID)))
            bash = use.get(USE_NAME) == BASH_TOOL
            if not bash and block.get(RESULT_ERROR) is not True:
                continue
            call = (
                as_dict(use.get(USE_INPUT)).get(BASH_COMMAND)
                if bash
                else use.get(USE_NAME)
            )
            call = " ".join(str(call).split())
            text = result_text(block.get(CONTENT))
            found.extend(
                (m.group(1), "is not a valid shim", True, call, False)
                for m in SHIM_ERROR.finditer(text)
            )
            for m in NOT_FOUND.finditer(text):
                program = m.group("bash") or m.group("zsh")
                typed = m.group("prefix") in RUN_SHELLS
                found.append(
                    (program, "command not found", program in INTERPRETERS, call, typed)
                )
    return found


def case_skill_dirs(case, root):
    try:
        names = sorted(entry.name for entry in (Path(root) / "skills").iterdir())
    except (OSError, TypeError):
        return None
    plugin = Path(_norm_path(root)).name
    requiring = skill_graders(case, root)[0]
    accepted = []
    for grader in as_list(case.get(CASE_GRADER_DEFS)):
        if grader.get(GRADER_NAME) not in requiring:
            continue
        pattern = grader_input_match(case, grader, root)
        try:
            found = re.compile(pattern) if pattern is not None else None
        except re.error:
            return None
        accepted += [
            n
            for n in names
            if found is None
            or any(found.search(json.dumps({"skill": s})) for s in (n, f"{plugin}:{n}"))
        ]
    dirs = [Path(root) / "skills" / n for n in dict.fromkeys(accepted)]
    return [str(d) for d in dirs if d.is_dir()] or None


def declared_tools(case, root):
    case_dir = case.get(CASE_DIR)
    if not isinstance(case_dir, str):
        return ""
    values = []
    for name in (CASE_PROMPT, CASE_YAML):
        text = read_text(str(Path(root) / case_dir / name)) or ""
        if name == CASE_PROMPT:
            parts = text.split("---", 2)
            text = parts[1] if text.startswith("---") and len(parts) == 3 else ""
        values += [m.group(1) for m in ALLOWED_TOOLS_KEY.finditer(text)]
    return "\n".join(values)


def _read_text_lossy(path: Path) -> str | None:
    try:
        return path.read_text(encoding="utf-8", errors="replace")
    except OSError:
        return None


def skill_named_text(case, root):
    dirs = case_skill_dirs(case, root)
    if dirs is None:
        return None
    texts = [declared_tools(case, root)]
    for top in dirs:
        for parent, _, files in os.walk(top):
            for name in files:
                content = _read_text_lossy(Path(parent) / name)
                if content is not None:
                    texts.append(content)
    return "\n".join(texts)


def check_programs(runs, root=None):
    failed, warned, named = [], [], {}
    for r in runs:
        found = start_failures(r)
        if not found:
            continue
        key = id(r.case)
        if key not in named:
            named[key] = skill_named_text(r.case, root)
        text = named[key]
        firsts = {}
        for program, failure, fatal, call, typed in found:
            unnamed = (
                fatal
                and failure == "command not found"
                and typed
                and text is not None
                and not re.search(rf"(?<![\w.-]){re.escape(program)}(?![\w-])", text)
            )
            pair = (program, failure)
            was_fatal, was_unnamed, call = firsts.get(pair, (False, True, call))
            firsts[pair] = (
                was_fatal or (fatal and not unnamed),
                was_unnamed and unnamed,
                call,
            )
        fatal = any(f[0] for f in firsts.values())
        detail = "{}: {} ({})".format(
            r.where,
            "; ".join(
                "{} {}, first in `{}`{}".format(
                    program,
                    failure,
                    call,
                    ", not named by the case's skill" if unnamed else "",
                )
                for (program, failure), (_, unnamed, call) in firsts.items()
            ),
            r.trace_path,
        )
        (failed if fatal else warned).append(detail)
    if failed:
        count = plural(len(failed), "run")
        return (
            FAIL,
            f"a program failed to start in {count}",
            failed + warned,
            f"a program the skill runs failed to start in {count}, so the score measures"
            " the missing program, not the skill",
        )
    if warned:
        count = plural(len(warned), "run")
        return (
            WARN,
            f"a command was not found in {count}",
            warned,
            f"command not found in {count}",
        )
    return PASS, "no trace shows a shim error or command not found", [], None


def slash_skill(case: dict[str, Any], root: str | None) -> str | None:
    """The skill of this plugin the case's prompt slash-invokes, or None."""
    prompt: object = case.get(CASE_PROMPT_TEXT)
    found = SLASH_SKILL.match(prompt) if isinstance(prompt, str) else None
    if not found or not root:
        return None
    plugin = Path(root).name
    return found.group(1) if found.group(1).startswith(plugin + ":") else None


def slash_args(case: dict[str, Any]) -> str:
    """The text after the slash command that opens the case's prompt."""
    prompt: object = case.get(CASE_PROMPT_TEXT)
    if not isinstance(prompt, str):
        return ""
    found = SLASH_SKILL.match(prompt)
    return prompt[found.end() :].strip() if found else ""


def call_names(skill: str) -> tuple[str, str, str]:
    """The names a Skill call can give a plugin skill."""
    return skill, skill.split(":", 1)[1], "/" + skill


def skill_inputs(skill: str, args: str = "") -> list[str]:
    """The Skill call inputs that name a plugin skill, by its full name, short
    name or slash form: with no args, empty args and the slash command's own
    args, in both JSON spacings."""
    names = call_names(skill)
    calls: list[dict[str, str]] = [{"skill": name} for name in names]
    calls += [
        {"skill": name, "args": given}
        for name in names
        for given in dict.fromkeys(("", args))
    ]
    return [
        json.dumps(call, separators=separators, ensure_ascii=False)
        for call in calls
        for separators in ((", ", ": "), (",", ":"))
    ]


def names_skill(pattern: str | None, skill: str, args: str = "") -> bool:
    """True when the pattern matches a call to the skill; a missing or invalid
    pattern counts as naming it."""
    if pattern is None:
        return True
    try:
        found = re.compile(pattern)
    except re.error:
        return True
    return any(found.search(text) for text in skill_inputs(skill, args))


def targets_other_skill(
    pattern: str | None, invoked: str, root: str, args: str = ""
) -> bool:
    """True when the pattern matches a call to a skill of this plugin other than
    the invoked one."""
    try:
        names = [entry.name for entry in (Path(root) / "skills").iterdir()]
        if pattern is None:
            return False
        found = re.compile(pattern)
    except (OSError, re.error, TypeError):
        return False
    plugin = invoked.split(":", 1)[0]
    return any(
        found.search(text)
        for name in names
        if f"{plugin}:{name}" != invoked
        for text in skill_inputs(f"{plugin}:{name}", args)
    )


def dispatch_graders(
    case: dict[str, Any], requiring: list[str], root: str
) -> tuple[str | None, set[str]]:
    """Required Skill graders that match a call to another skill of this plugin
    and not one to the skill the prompt slash-invokes: they score that skill's
    dispatch, not its firing."""
    invoked = slash_skill(case, root)
    if invoked is None:
        return None, set()
    args = slash_args(case)
    defs: dict[object, dict[str, Any]] = {
        g.get(GRADER_NAME): g for g in as_list(case.get(CASE_GRADER_DEFS))
    }
    dispatch: set[str] = set()
    for name in requiring:
        if name not in defs:
            continue
        pattern = grader_input_match(case, defs[name], root)
        if not names_skill(pattern, invoked, args) and targets_other_skill(
            pattern, invoked, root, args
        ):
            dispatch.add(name)
    return invoked, dispatch


def own_skills(root: str) -> list[str]:
    """The full name of every skill in the plugin's skills directory."""
    plugin = Path(root).name
    try:
        return [f"{plugin}:{entry.name}" for entry in (Path(root) / "skills").iterdir()]
    except OSError:
        return []


def own_names(skill: str) -> tuple[str, ...]:
    """call_names and the short name's slash form."""
    return (*call_names(skill), "/" + skill.split(":", 1)[1])


def names_only_outside(pattern: str | None, own: list[str]) -> bool:
    """True when the pattern names one skill value and no skill in own can be
    it. The value is the one after a "skill" key or before an "args" key, made
    of literal names, (?:) groups, alternatives, ? and [^"]*, so it cannot run
    on into the args. Any other pattern is False, and so is one with an
    alternative after the value or with the plugin's own name in it."""
    if pattern is None or not own:
        return False
    keyed = KEYED_SKILL.match(pattern)
    found = keyed or UNKEYED_SKILL.match(pattern)
    if not found or "|" in pattern[found.end() :]:
        return False
    if re.search(r"[|()]", re.sub(r"\(\?:[^()]*\)", "", found.group(1))):
        return False
    prefix = own[0].split(":", 1)[0]
    if re.search(rf"(?<![\w-]){re.escape(prefix)}(?![\w-])", found.group(1)):
        return False
    try:
        re.compile(pattern)
        value = re.compile("{}(?:{})\\Z".format("\\A" if keyed else "", found.group(1)))
    except re.error:
        return False
    return not any(value.search(name) for s in own for name in own_names(s))


def own_skill_ran(run: Run, own: list[str]) -> bool:
    """True when the run's trace holds a Skill call to a skill in own and a
    result for it that is not an error. A short name the init line lists as a
    skill of its own is not a call to the plugin's."""
    listed: object = init_line(run).get(TRACE_SKILLS)
    others = listed if isinstance(listed, list) else []
    names = [
        name
        for skill in own
        for name in own_names(skill)
        if name.lstrip("/") == skill or name.lstrip("/") not in others
    ]
    calls: list[object] = []
    for line in run.trace or []:
        for block in as_list(as_dict(line.get(MESSAGE)).get(CONTENT)):
            if block.get(BLOCK_TYPE) == TOOL_USE and block.get(USE_NAME) == SKILL_TOOL:
                if as_dict(block.get(USE_INPUT)).get("skill") in names:
                    calls.append(block.get(USE_ID))
            elif (
                block.get(BLOCK_TYPE) == TOOL_RESULT
                and block.get(RESULT_USE_ID) in calls
                and block.get(RESULT_ERROR) is not True
            ):
                return True
    return False


def outside_graders(
    case: dict[str, Any], requiring: list[str], own: list[str], root: str
) -> set[str]:
    """Required Skill graders that name only a skill this plugin does not have:
    they score a call to it, not this plugin's skill firing. None when the case
    also forbids a Skill call that could be to one of the plugin's skills."""
    outside: set[str] = set()
    for grader in as_list(case.get(CASE_GRADER_DEFS)):
        config = as_dict(grader.get(GRADER_CONFIG))
        if (
            grader.get(GRADER_TYPE) != FIRE_GRADER_TYPE
            or config.get(CONFIG_TOOL) != SKILL_TOOL
        ):
            continue
        if names_only_outside(grader_input_match(case, grader, root), own):
            outside.add(grader.get(GRADER_NAME))
        elif config.get(CONFIG_MAX) == 0:
            return set()
    return outside.intersection(requiring)


def slash_fired(run: Run, skill: str) -> bool:
    """True when the run's init line lists the slash-invoked skill and the trace
    shows no failed pre-computed command."""
    skills: object = init_line(run).get(TRACE_SKILLS)
    return isinstance(skills, list) and skill in skills and load_failure(run) is None


def _run_fire_verdicts(run, requiring, invoked, dispatch, own_outside):
    own, outside = own_outside
    results = {g.get(GRADER_NAME): g for g in as_list(run.row.get(RUN_GRADERS))}
    slash = invoked is not None and slash_fired(run, invoked)
    excused: set[str] = outside | dispatch if slash else set()
    names = [n for n in requiring if n not in excused]
    ungraded = any(
        n in results and not isinstance(results[n].get(GRADER_PASSED), bool)
        for n in excused
    )
    verdicts = [results[n].get(GRADER_PASSED) for n in names if n in results]
    if not names and all(n in results for n in requiring):
        verdicts = [True]
    elif verdicts and outside and not slash:
        verdicts.append(invoked is None and own_skill_ran(run, own))
    if verdicts and ungraded:
        verdicts.append(None)
    return verdicts


def _format_fire_result(tallies, notes, measured, measured_fire):
    unfired, unread, checked, unknown = tallies
    fired = sum(f for f, _ in measured.values())
    probed = sum(n for _, n in measured.values())
    label = "measured cases" if set(measured) & measured_fire else "invocation probes"
    if measured:
        notes.append(
            f"{label} fired in {fired} of {plural(probed, 'with-arm run')}, the measured rate, not gated"
        )
    rates = [
        f"measured: case {name} fired in {f} of {plural(n, 'with-arm run')}"
        for name, (f, n) in measured.items()
        if f < n
    ]
    tail = ("; " + "; ".join(notes)) if notes else ""
    fired_in = f"fired in {plural(checked, 'with-arm run')}"
    if measured and not checked:
        fired_in = f"no should-trigger case outside the {label}"
    if unfired:
        return (
            FAIL,
            f"{len(unfired)} of {len(unfired) + checked + len(unread)} with-arm runs of should-trigger cases did not fire{tail}",
            ["unfired: " + u for u in unfired] + unread + rates,
            f"the skill did not fire in {plural(len(unfired), 'with-arm run')} of a should-trigger case",
        )
    if unread:
        return (
            UNCHECKED,
            f"{plural(len(unread), 'run')} carry no skill-fired result{tail}",
            unread,
            f"skill firing unchecked in {plural(len(unread), 'run')}",
        )
    if unknown or rates:
        return (
            WARN,
            fired_in + tail,
            rates,
            f"{label} fired in {fired} of {plural(probed, 'run')}" if rates else None,
        )
    if measured and not checked:
        return PASS, fired_in + tail, [], None
    return (
        PASS,
        f"fired in all {plural(checked, 'with-arm run')} of should-trigger cases{tail}",
        [],
        None,
    )


def check_fired(cases, runs, root, measured_fire=frozenset()):
    unfired, unread, controls, unknown, checked, unloaded = [], [], [], [], 0, 0
    measured = {}
    own = own_skills(root) if root else []
    for case in cases:
        requiring, _ = skill_graders(case, root)
        if is_control(case, root):
            controls.append(case.get(CASE_NAME))
            continue
        if not requiring:
            unknown.append(case.get(CASE_NAME))
            continue
        probe = is_probe(case, root) or case.get(CASE_NAME) in measured_fire
        invoked, dispatch = dispatch_graders(case, requiring, root)
        outside = outside_graders(case, requiring, own, root)
        for r in runs:
            if r.case is not case or r.arm != "with":
                continue
            verdicts = _run_fire_verdicts(
                r, requiring, invoked, dispatch, (own, outside)
            )
            if not verdicts:
                unread.append(f"{r.where}: no skill-fired grader result")
            elif probe:
                tally = measured.setdefault(case.get(CASE_NAME), [0, 0])
                tally[0] += all(v is True for v in verdicts)
                tally[1] += 1
            elif all(v is True for v in verdicts):
                checked += 1
                unloaded += bool(load_failure(r))
            else:
                unfired.append(f"{r.where} ({r.trace_path or 'no trace'})")
    notes = []
    if unloaded:
        notes.append(
            f"{unloaded} of the fired runs failed to load the skill (check skill loaded)"
        )
    if controls:
        notes.append("exempt as no-trigger controls: {}".format(", ".join(controls)))
    if unknown:
        notes.append(
            "no skill-fired grader, so not checked: {}".format(", ".join(unknown))
        )
    return _format_fire_result(
        (unfired, unread, checked, unknown), notes, measured, measured_fire
    )


def check_probe_tools(runs, root):
    """An invocation-probe run whose session could call a tool the emitted README
    removes ran without that run line: in its empty workspace those calls are
    denied, and a subagent it dispatches outlives the run's timeout. Warns, and
    names the fix, since the denial and error checks already judge the runs. A
    probe run with no trace, no init line or no tools list on it is unread: none
    read is UNCHECKED, some unread a warning."""
    found = {}
    probes, unread = 0, []
    for r in runs:
        if not is_probe(r.case, root):
            continue
        probes += 1
        tools = init_tools(r)
        if tools is None:
            unread.append(r)
            continue
        extra = ", ".join(t for t in tools if t in PROBE_REMOVED_TOOLS)
        if extra:
            found.setdefault(extra, []).append(r)
    if not probes:
        return PASS, "no invocation-probe case", [], None
    unread_details = [
        "{}: no init tools list ({})".format(r.where, r.trace_path or "no trace")
        for r in unread
    ]
    if len(unread) == probes:
        return (
            UNCHECKED,
            "no invocation-probe run's init tools list could be read",
            unread_details,
            "probe tools unchecked in {} with no readable init tools list".format(
                plural(len(unread), "run")
            ),
        )
    summary, reasons = [], []
    if found:
        summary.append(
            "{} of invocation-probe cases could call {}; run the emitted README's"
            " line, --disallow-tools Read Glob Grep Agent, so a probe run cannot be"
            " denied a search or outlive its timeout in a subagent".format(
                plural(sum(len(rs) for rs in found.values()), "run"),
                "/".join(PROBE_REMOVED_TOOLS),
            )
        )
        reasons.append(
            "invocation probes ran without --disallow-tools Read Glob Grep Agent"
        )
    if unread:
        summary.append(
            "{} with no readable init tools list".format(
                plural(len(unread), "probe run")
            )
        )
        reasons.append("probe tools unread in {}".format(plural(len(unread), "run")))
    if summary:
        return (
            WARN,
            "; ".join(summary),
            [
                "{}: {}, first {}".format(tools, plural(len(rs), "run"), rs[0].where)
                for tools, rs in found.items()
            ]
            + unread_details,
            "; ".join(reasons),
        )
    return (
        PASS,
        "no invocation-probe run could call Read, Glob, Grep or Agent",
        [],
        None,
    )


def recorded(result, keys):
    for scope in (result, as_dict(result.get(SUITE))):
        for key in keys:
            if isinstance(scope.get(key), str) and scope.get(key):
                return scope[key]
    return None


def check_models(result, runs):
    traced = [r for r in runs if r.trace is not None]
    used = [(model, r) for r in traced for model in _model_id.lead_models(r.trace)]
    stated = recorded(result, MODEL_KEYS)
    names = [model for model, _ in used] + [stated] * _model_id.is_full(stated)
    models = {
        name: [r for model, r in used if _model_id.same_model(model, name)]
        for name in _model_id.distinct(names)
    }
    judge = recorded(result, JUDGE_MODEL_KEYS)
    version = result.get(CLAUDE_VERSION) or "not recorded"
    judge_text = (
        f"judge model {judge}"
        if judge
        else "judge model not recorded in the result or the traces; record the --judge-model the run used"
    )
    if len(models) > 1:
        details = [
            "{}: {}".format(model, ", ".join(r.where for r in rs) or "the result file")
            for model, rs in sorted(models.items())
        ]
        return (
            FAIL,
            f"runs used {len(models)} different models; {judge_text}",
            details,
            ("runs used different models ({})".format(", ".join(sorted(models)))),
        )
    if not models:
        return (
            WARN,
            f"model not recorded in the result or the traces; Claude Code {version}; {judge_text}",
            [],
            None,
        )
    ((model, rs),) = models.items()
    status = PASS if judge else WARN
    return (
        status,
        f"model {model} in {len(rs)} of {len(runs)} traces; Claude Code {version}; {judge_text}",
        [],
        None,
    )


def check_votes(runs):
    details = []
    for r in runs:
        for grader in as_list(r.row.get(RUN_GRADERS)):
            votes = grader.get(GRADER_VOTES)
            if isinstance(votes, list) and len(set(map(bool, votes))) > 1:
                details.append(
                    "{}, grader {}: {}".format(
                        r.where,
                        grader.get(GRADER_NAME),
                        " ".join("PASS" if v else "FAIL" for v in votes),
                    )
                )
    if details:
        return (
            WARN,
            "{}; read its explanation and evidence before trusting it".format(
                plural(len(details), "split vote")
            ),
            details,
            None,
        )
    return PASS, "no split llm judge vote", [], None


def arm_score(case, arm):
    scores = [r.get(RUN_SCORE) for r in as_list(as_dict(case.get(CASE_ARMS)).get(arm))]
    if not scores or not all(is_number(s) for s in scores):
        return None
    return sum(scores) / len(scores)


def check_ceiling(cases, arms):
    if "without" not in arms:
        return PASS, "no without-arm in this run, so no ceiling to read", [], None
    at_ceiling, deltas = [], []
    for case in cases:
        with_score, without_score = arm_score(case, "with"), arm_score(case, "without")
        if without_score is None or with_score is None:
            continue
        if without_score >= FULL_SCORE - 1e-9:
            at_ceiling.append(case.get(CASE_NAME))
        else:
            deltas.append(with_score - without_score)
    if not at_ceiling:
        return PASS, "no case has its without-arm at 1.00", [], None
    rest = (
        "the delta over the other {} is {:+.2f}".format(
            plural(len(deltas), "case"), sum(deltas) / len(deltas)
        )
        if deltas
        else "no case is left for a delta"
    )
    return (
        WARN,
        "without-arm already at 1.00 in {}; excluded from the delta, and {}".format(
            ", ".join(at_ceiling), rest
        ),
        [],
        None,
    )


def case_scope(
    checks: list[tuple[str, tuple[str, str, list[str], str | None]]],
    cases: list[dict[str, object]],
    denied_cases: list[str],
) -> str:
    """The ` case-scoped: <names>` suffix when permission denials is the only
    check that failed and every case it counted carries a unique plain name:
    each run is its own session, so a denial in one case's run left every
    other case's score untouched. Empty otherwise."""
    failing = [
        name for name, (status, _, _, _) in checks if status in (FAIL, UNCHECKED)
    ]
    names = [str(c.get(CASE_NAME)) for c in cases]
    if (
        failing != ["permission denials"]
        or not denied_cases
        or not all(
            CASE_SCOPE_NAME.match(n) and names.count(n) == 1 for n in denied_cases
        )
    ):
        return ""
    return " case-scoped: {}".format(" ".join(denied_cases))


def main(argv=None):
    if sys.version_info < MIN_PYTHON:
        sys.stderr.write(
            f"error: run-validity needs Python {MIN_PYTHON[0]}.{MIN_PYTHON[1]} or newer\n"
        )
        return 2
    parser = argparse.ArgumentParser(
        prog="run-validity",
        description=__doc__,
        formatter_class=argparse.RawDescriptionHelpFormatter,
    )
    parser.add_argument("result", help="path to aggregate-result.json")
    parser.add_argument(
        "--runs",
        type=int,
        required=True,
        help="the run count the eval was invoked with",
    )
    parser.add_argument(
        "--scaffolded",
        action="store_true",
        help="the eval was invoked with --scaffold",
    )
    parser.add_argument(
        "--measured-fire",
        action="append",
        default=[],
        metavar="CASE",
        help="a should-trigger case whose firing is the quantity compared (repeatable)",
    )
    parser.add_argument(
        "--own-copy-search-warns",
        action="store_true",
        help="a negative control's broken copy: a finished run's ungraded denied"
        " Read, Grep or Glob of its own plugin copy warns",
    )
    parser.add_argument(
        "--count-unread-denials",
        action="store_true",
        help="a run whose only denials are non-network calls no grader of its case"
        " reads warns and stays in the score (reading-results.md, Counted denials)",
    )
    args = parser.parse_args(argv)
    if args.runs < 1:
        sys.stderr.write("error: --runs must be 1 or more\n")
        return 2
    try:
        with Path(args.result).open(encoding="utf-8") as handle:
            result = json.load(handle)
    except (OSError, ValueError) as error:
        sys.stderr.write(f"error: cannot read {args.result} ({error})\n")
        return 2
    if not isinstance(result, dict):
        sys.stderr.write(f"error: {args.result} is not a result document\n")
        return 2

    base = str(_resolve_safe(args.result).parent)
    suite = as_dict(result.get(SUITE))
    root = resolve(suite.get(SUITE_ROOT), base)
    plugin_roots = [
        _norm_path(p)
        for p in [root]
        + [
            resolve(plugin.get(PLUGIN_PATH), base)
            for plugin in as_list(suite.get(SUITE_PLUGINS))
        ]
        if p
    ]
    arms = ("with",) if suite.get(SUITE_ABLATION) == ONE_ARM_ABLATION else ARMS
    cases = as_list(result.get(CASES))
    runs = [
        Run(case, arm, index, row, base)
        for case in cases
        for arm in ARMS
        for index, row in enumerate(as_list(as_dict(case.get(CASE_ARMS)).get(arm)), 1)
    ]
    unresolved = [r for r in runs if r.trace is None]
    denied_cases: list[str] = []

    checks = [
        ("complete", check_complete(result, runs)),
        ("paid graders", check_paid(runs)),
        ("run errors", check_errors(runs, root)),
        ("row count", check_rows(cases, args.runs, arms, root)),
        ("scaffold", check_scaffold(cases, root, args.scaffolded)),
    ]
    lines = []
    for name, (status, summary, details, _) in checks:
        lines.append(f"check {name}: {status} ({summary})")
        lines += ["  " + d for d in details]
    if unresolved:
        lines.append(
            f"traces: {len(unresolved)} of {len(runs)} tracePaths do not resolve"
            " (the run needs --keep-temp, and its"
            " directories must still exist); permission denials, probe tools and the"
            " trace model are unchecked for those runs, and plugins loaded warns for"
            " each with-arm run among them"
        )
        lines += [
            "  {}: {}".format(r.where, r.trace_path or "no tracePath")
            for r in unresolved
        ]
    else:
        lines.append(f"traces: {len(runs)} of {len(runs)} tracePaths resolve")
    later = [
        ("session started", check_started(runs)),
        ("skill loaded", check_loaded(runs, root, frozenset(args.measured_fire))),
        (
            "plugins loaded",
            check_plugins_loaded(runs, suite_plugins(suite, base), root),
        ),
        ("programs started", check_programs(runs, root)),
        (
            "permission denials",
            check_denials(
                runs,
                plugin_roots,
                root,
                DenialOptions(
                    plugin_names=tuple(name for name, _ in suite_plugins(suite, base)),
                    flags=frozenset(
                        flag
                        for flag, on in (
                            ("own-copy-search-warns", args.own_copy_search_warns),
                            ("count-unread-denials", args.count_unread_denials),
                        )
                        if on
                    ),
                    scope=denied_cases,
                ),
            ),
        ),
        ("skill fired", check_fired(cases, runs, root, frozenset(args.measured_fire))),
        ("probe tools", check_probe_tools(runs, root)),
        ("models", check_models(result, runs)),
        ("judge votes", check_votes(runs)),
        ("ceiling", check_ceiling(cases, arms)),
    ]
    for name, (status, summary, details, _) in later:
        lines.append(f"check {name}: {status} ({summary})")
        lines += ["  " + d for d in details]
    checks += later

    reasons = [
        reason for _, (status, _, _, reason) in checks if status in (FAIL, UNCHECKED)
    ]
    warned = [
        reason or name for name, (status, _, _, reason) in checks if status == WARN
    ]
    for line in lines:
        print(line)
    print(bash_line(runs, arms))
    if reasons:
        print(
            "verdict: INVALID ({}){}".format(
                "; ".join(reasons), case_scope(checks, cases, denied_cases)
            )
        )
        return 1
    print(
        "verdict: VALID"
        + (" (warnings: {})".format(", ".join(warned)) if warned else "")
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
