"""Single origin of the hygiene engine's command-line grammar.

Two consumers read this declaration and must never restate it:

* ``hygiene.py`` ``build_parser`` derives every argparse subparser from it, so
  the engine accepts exactly the flags declared here.
* ``destructive_guard.py`` ``classify_exact_engine_command`` validates a literal
  shell invocation against it through ``match_invocation``, so the always-on
  guard admits exactly the shapes the engine parses and nothing wider.

A flag added here is therefore accepted by the engine and admitted by the guard
in the same edit; a flag added to either consumer directly has nowhere to go.

The guard is stricter than argparse on purpose, and the declaration carries
that asymmetry explicitly rather than leaving it to a positional restatement:

* ``required`` flags must open the invocation, in declaration order, before any
  optional flag. argparse accepts them in any order; the guard does not, so one
  canonical spelling is the only one it admits.
* A ``required`` flag that takes no value (``apply --execute``) is required by
  the GUARD only. The parser keeps it optional so the engine can refuse an
  ``apply`` without it with its own diagnostic instead of an argparse usage
  error.
* A ``required`` flag that is also ``repeatable`` takes its first use at its
  place in the head and may repeat among the optional flags.
* Optional flags follow the required head in any order, each at most once
  unless ``repeatable``; every value must be a literal argument (non-empty, not
  flag-shaped) and pass the flag's ``pattern`` or ``choices``. A flag whose
  value the guard can only judge with context it alone holds names an
  ``external_check``; the guard supplies that callable to ``match_invocation``.
  ``--data-root`` is one such flag, and the guard also requires it to be
  present: the parser keeps it optional so a state-writing subcommand can refuse
  its absence with the engine's own diagnostic, and an invocation without it is
  not admitted. The engine's file arguments (``--snapshot``, ``--plan``,
  ``--paths``, ``--vcs-evidence``, ``--output``, ``--report``) are the others:
  each must be an absolute path whose real location is inside that authorized
  root and on none of the state the engine and its hooks own there.
* ``requires`` names another flag that must also be present.
* A subcommand's ``one_of`` groups name optional flags of which exactly one
  must be present. The parser declares each group as a required mutually
  exclusive group; the guard admits the members in the optional tail and
  refuses an invocation carrying none or more than one.
* ``preview --tier`` and ``preview --path`` travel together. The engine refuses
  either one alone, or ``--tier`` beside ``--plan``, before it reads the plan:
  ``requires`` cannot state a pairing with a ``one_of`` member.
* ``example`` is one literal the flag admits, carried beside the ``pattern``
  that enforces it so an invocation of any subcommand can be built from this
  declaration alone. That is what lets the agreement suite exercise a newly
  declared flag against both consumers without a test edit. Every value-taking
  flag has one except those naming an ``external_check``, whose only admissible
  value is context the guard resolves at runtime.

This module sits on the always-on ``Bash|PowerShell`` PreToolUse path, so it
imports only the standard library (the platform's lock module only when the
run-marker lock is taken) and builds its tables once at import.
"""

from __future__ import annotations

import re
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any

import data_root_state

TIERS = frozenset({"high", "medium", "low"})

AUTHORIZED_DATA_ROOT = "authorized-data-root"

DATA_ROOT_FLAG = "--data-root"

AUTHORIZED_DATA_ROOT_FILE = "file-inside-authorized-data-root"

RUN_MARKER_DIRNAME = data_root_state.RUN_MARKER_DIRNAME
ENGINE_OWNED_DIRS = data_root_state.ENGINE_OWNED_DIRS
ENGINE_OWNED_FILES = data_root_state.ENGINE_OWNED_FILES

RUN_IDLE_TIMEOUT_SECONDS = data_root_state.RUN_IDLE_TIMEOUT_SECONDS

RUN_LOCK_FILENAME = data_root_state.RUN_LOCK_FILENAME

sanitize_session_id = data_root_state.sanitize_session_id
run_marker_filename = data_root_state.run_marker_filename
run_marker_lock = data_root_state.run_marker_lock
is_engine_owned = data_root_state.is_engine_owned


def inline_plan_path(snapshot: str, tier: str) -> str:
    """The fixed plan file an inline ``preview`` writes beside its snapshot."""
    return str(Path(snapshot).parent / f"plan-{tier}.json")


@dataclass(slots=True)
class Flag:
    """One command-line flag, as the parser declares it and the guard admits it."""

    name: str
    takes_value: bool = field(default=True, kw_only=True)
    required: bool = field(default=False, kw_only=True)
    repeatable: bool = field(default=False, kw_only=True)
    choices: frozenset[str] | None = field(default=None, kw_only=True)
    pattern: re.Pattern[str] | None = field(default=None, kw_only=True)
    external_check: str | None = field(default=None, kw_only=True)
    requires: str | None = field(default=None, kw_only=True)
    value_type: str | None = field(default=None, kw_only=True)
    metavar: str | None = field(default=None, kw_only=True)
    example: str | None = field(default=None, kw_only=True)
    help: str | None = field(default=None, kw_only=True)

    def __post_init__(self) -> None:
        if isinstance(self.pattern, str):
            self.pattern = re.compile(self.pattern)

    @property
    def dest(self) -> str:
        """The argparse attribute name (``--max-depth`` -> ``max_depth``)."""
        return self.name.lstrip("-").replace("-", "_")


class Subcommand:
    """One engine subcommand: its parser help and its flags in declaration order."""

    __slots__ = ("_by_name", "flags", "help", "name", "one_of", "optional", "required")

    def __init__(
        self,
        name: str,
        flags: tuple[Flag, ...],
        *,
        help: str | None = None,
        one_of: tuple[tuple[str, ...], ...] = (),
    ):
        self.name = name
        self.help = help
        self.flags = flags
        self.required = tuple(flag for flag in flags if flag.required)
        self.optional = tuple(flag for flag in flags if not flag.required)
        self._by_name = {flag.name: flag for flag in flags}
        optional_names = {flag.name for flag in self.optional}
        grouped = [member for group in one_of for member in group]
        if (
            any(len(group) < 2 for group in one_of)
            or len(grouped) != len(set(grouped))
            or not set(grouped) <= optional_names
        ):
            raise ValueError(
                f"{name}: one_of groups must be disjoint optional flags, two or more each"
            )
        self.one_of = one_of

    def flag(self, name: str) -> Flag | None:
        return self._by_name.get(name)


def _data_root_flag() -> Flag:
    return Flag(DATA_ROOT_FLAG, external_check=AUTHORIZED_DATA_ROOT)


def _file_flag(name: str, **options: Any) -> Flag:
    return Flag(name, external_check=AUTHORIZED_DATA_ROOT_FILE, **options)


_IMMEDIATE_BASENAME = r"(?!\.\.?$)[^/\\]+"

SUBCOMMANDS: tuple[Subcommand, ...] = (
    Subcommand(
        "scan",
        (
            Flag("--target", required=True, example="target-dir"),
            _file_flag("--output", required=True),
            Flag("--policy", example="policy.json"),
            Flag(
                "--user-policy",
                example="policy.json",
                help="the file the policy_file userConfig option names",
            ),
            Flag("--project-dir", example="project-dir"),
            Flag(
                "--in-flight-refs",
                example="in-flight-refs.json",
                help=(
                    "JSON file of absolute paths referenced by open work "
                    "(issue, PR, handoff); entries at or under one are not "
                    "preselected"
                ),
            ),
            _data_root_flag(),
            Flag(
                "--max-depth",
                pattern=re.compile(r"[1-9][0-9]{0,3}"),
                value_type="int",
                example="3",
            ),
            Flag("--confirmed-large-scan", takes_value=False),
            Flag(
                "--quiet",
                takes_value=False,
                help=(
                    "omit children_rollup from stdout and shorten the note; the "
                    "snapshot file still carries every row, so read per-child "
                    "detail there. Stdout shaping only: the scan itself is "
                    "unchanged"
                ),
            ),
            Flag(
                "--sizes-only",
                takes_value=False,
                help=(
                    "walk the target for exact per-child byte totals only; "
                    "writes no per-entry inventory and is not subject to the "
                    "inventory entry cap"
                ),
            ),
            Flag(
                "--root-children",
                takes_value=False,
                help=(
                    "inventory only explicitly selected immediate children "
                    "of the target: directories and regular files, non-OS "
                    "ones on a volume root (OS-managed or not), so approved "
                    "children can be re-inventoried in one snapshot without "
                    "a whole-tree walk"
                ),
            ),
            Flag(
                "--root-child",
                repeatable=True,
                pattern=re.compile(_IMMEDIATE_BASENAME),
                requires="--root-children",
                metavar="NAME",
                example="Projects",
                help=(
                    "immediate child basename to audit under "
                    "--root-children; repeatable; never inferred"
                ),
            ),
        ),
        help="inventory a target without mutating it",
    ),
    Subcommand(
        "inventory",
        (
            Flag("--target", required=True, example="target-dir"),
            _data_root_flag(),
            Flag("--policy", example="policy.json"),
            Flag(
                "--user-policy",
                example="policy.json",
                help="the file the policy_file userConfig option names",
            ),
            Flag("--project-dir", example="project-dir"),
            Flag(
                "--deep",
                takes_value=False,
                help=(
                    "list every level of the target instead of its immediate "
                    "children; the default when the target is the user's home "
                    "directory"
                ),
            ),
        ),
        help=(
            "report each entry's producer, disposition and reason; writes a "
            "report that preview and apply never accept"
        ),
    ),
    Subcommand(
        "preview",
        (
            _file_flag("--snapshot", required=True),
            _file_flag("--plan", help="tier plan file; the form with candidate prose"),
            Flag(
                "--path",
                repeatable=True,
                metavar="RELATIVE",
                example="relative/exact.tmp",
                help=(
                    "snapshot-relative path of the tier, inline; repeatable; needs "
                    "--tier, and the engine writes the tier's plan file itself"
                ),
            ),
            Flag(
                "--tier",
                choices=TIERS,
                example="high",
                help="the one tier of the inline --path form",
            ),
            _data_root_flag(),
        ),
        one_of=(("--plan", "--path"),),
    ),
    Subcommand(
        "handoff-verify",
        (
            _file_flag("--snapshot", required=True),
            _file_flag(
                "--paths",
                help="approved-path list file; the multi-path reporting form",
            ),
            Flag(
                "--path",
                repeatable=True,
                metavar="RELATIVE",
                example="relative/exact.tmp",
                help=(
                    "snapshot-relative approved path, inline; repeatable; "
                    "one path is the per-deletion form"
                ),
            ),
            _file_flag("--vcs-evidence"),
            _data_root_flag(),
        ),
        help="re-verify approved paths for the manual handoff lane (read-only)",
        one_of=(("--paths", "--path"),),
    ),
    Subcommand(
        "catalog",
        (
            _file_flag("--snapshot", required=True),
            Flag(
                "--run-id",
                required=True,
                pattern=re.compile(r"[A-Za-z0-9][A-Za-z0-9._-]{0,63}"),
                example="run-1",
            ),
            Flag("--findings", example="findings.json"),
            Flag("--answers", example="answers.json"),
            _data_root_flag(),
        ),
        help="record investigated entries under the data root (read-only on the target)",
    ),
    Subcommand(
        "apply",
        (
            Flag("--execute", takes_value=False, required=True),
            _file_flag("--snapshot", required=True),
            _file_flag("--plan", required=True),
            Flag("--confirm-tier", required=True, choices=TIERS, example="high"),
            Flag(
                "--approval-token",
                required=True,
                pattern=re.compile(r"[0-9a-f]{24}"),
                example="0123456789abcdef01234567",
            ),
            _file_flag("--report", required=True),
            _data_root_flag(),
        ),
    ),
    Subcommand(
        "handoff-apply",
        (
            Flag("--execute", takes_value=False, required=True),
            _file_flag("--snapshot", required=True),
            Flag(
                "--tier",
                required=True,
                choices=TIERS,
                example="medium",
                help=(
                    "the one approved tier; it may not rank above any path's "
                    "lowest hint confidence_ceiling"
                ),
            ),
            _file_flag("--report", required=True),
            Flag(
                "--path",
                required=True,
                repeatable=True,
                metavar="RELATIVE",
                example="relative/exact.tmp",
                help="snapshot-relative approved path; repeat it once per path",
            ),
            _file_flag("--vcs-evidence"),
            _data_root_flag(),
        ),
        help=(
            "verify each approved path of one tier as handoff-verify does, then "
            "remove it only on a clear verdict (Linux deletes, Windows recycles)"
        ),
    ),
)

SUBCOMMAND_NAMES: tuple[str, ...] = tuple(spec.name for spec in SUBCOMMANDS)
_SUBCOMMANDS_BY_NAME = {spec.name: spec for spec in SUBCOMMANDS}


def subcommand(name: str) -> Subcommand | None:
    return _SUBCOMMANDS_BY_NAME.get(name)


def is_argument(value: str) -> bool:
    """A literal flag value: non-empty and not itself flag-shaped."""
    return bool(value) and not value.startswith("-")


def literal_value_ok(flag: Flag, value: str) -> bool:
    """Everything about a value this declaration can judge without context."""
    if not is_argument(value):
        return False
    if flag.choices is not None and value not in flag.choices:
        return False
    return flag.pattern is None or flag.pattern.fullmatch(value) is not None


def match_invocation(
    name: str,
    words: list[str],
    external_checks: dict[str, object] | None = None,
) -> bool:
    """True when ``words`` (the tokens after the subcommand) are one exact shape.

    ``external_checks`` maps an ``external_check`` label to a callable taking
    the literal value and returning bool. A flag whose label has no callable
    fails closed.
    """
    return explain_mismatch(name, words, external_checks) is None


_TOKEN_CAP = 80


def clip_token(value: str) -> str:
    """A user-supplied token quoted for a message, capped so a paste stays short."""
    clipped = value if len(value) <= _TOKEN_CAP else value[: _TOKEN_CAP - 3] + "..."
    return repr(clipped)


def required_order(spec: Subcommand) -> str:
    """The required head of ``spec`` spelled in the one order the guard admits."""
    return ", ".join(flag.name for flag in spec.required)


def _order_rule(spec: Subcommand) -> str:
    if not spec.required:
        return "every flag is optional and may come in any order"
    return (
        f"required flags first, in order: {required_order(spec)}; "
        "then optional flags in any order"
    )


def _value_problem(flag: Flag, value: str, checks: dict[str, object]) -> str | None:
    if not is_argument(value):
        rule = "must be a literal, not empty or starting with '-'"
    elif flag.choices is not None and value not in flag.choices:
        rule = f"must be one of: {', '.join(sorted(flag.choices))}"
    elif flag.pattern is not None and flag.pattern.fullmatch(value) is None:
        rule = f"must match {flag.pattern.pattern}"
    elif flag.external_check is not None:
        check = checks.get(flag.external_check)
        if not (callable(check) and bool(check(value))):
            rule = f"is not the {flag.external_check}"
        else:
            return None
    else:
        return None
    return f"{flag.name} value {clip_token(value)} {rule}."


def _read_flag_value(
    flag: Flag, words: list[str], index: int, checks: dict[str, object]
) -> tuple[int, str | None]:
    if not flag.takes_value:
        return index, None
    if index >= len(words):
        return index, f"{flag.name} needs a value."
    return index + 1, _value_problem(flag, words[index], checks)


def _check_required_head(
    spec: Subcommand, words: list[str], checks: dict[str, object]
) -> tuple[int, str | None]:
    index = 0
    for flag in spec.required:
        if index >= len(words):
            return index, f"required flag {flag.name} is missing; {_order_rule(spec)}."
        if words[index] != flag.name:
            return (
                index,
                f"{clip_token(words[index])} is where required flag {flag.name} "
                f"belongs; {_order_rule(spec)}.",
            )
        index, problem = _read_flag_value(flag, words, index + 1, checks)
        if problem:
            return index, problem
    return index, None


def _check_optional_constraints(spec: Subcommand, seen: set[str]) -> str | None:
    for flag in spec.optional:
        if (
            flag.requires is not None
            and flag.name in seen
            and flag.requires not in seen
        ):
            return f"{flag.name} requires {flag.requires}."
    for group in spec.one_of:
        given = sorted(seen.intersection(group))
        if len(given) != 1:
            count = "none was" if not given else f"{len(given)} were"
            return f"give exactly one of {', '.join(group)}; {count} given."
    return None


def explain_mismatch(
    name: str,
    words: list[str],
    external_checks: dict[str, object] | None = None,
) -> str | None:
    """Name the first word ``match_invocation`` refuses and the rule it broke.

    ``match_invocation`` is this walk returning ``None``. Message text is built
    only on a refusal, so the admitting path pays for none of it.
    """
    spec = subcommand(name)
    if spec is None:
        return f"{clip_token(name)} is not an engine subcommand."
    checks = external_checks or {}
    index, problem = _check_required_head(spec, words, checks)
    if problem:
        return problem
    seen: set[str] = set()
    while index < len(words):
        word = words[index]
        flag = spec.flag(word)
        if flag is None:
            return f"{clip_token(word)} is not a {name} flag."
        if flag.required and not flag.repeatable:
            return (
                f"required flag {flag.name} is already given in the required head "
                "and cannot repeat."
            )
        if flag.name in seen and not flag.repeatable:
            return f"{flag.name} is not repeatable but is given twice."
        seen.add(flag.name)
        index, problem = _read_flag_value(flag, words, index + 1, checks)
        if problem:
            return problem
    return _check_optional_constraints(spec, seen)
