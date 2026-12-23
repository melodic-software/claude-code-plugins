"""CLI parser construction and non-scan, non-destructive subcommand handlers."""

from __future__ import annotations

import argparse
import json
from pathlib import Path
from typing import Any

import engine_grammar
import investigated_catalog

from hygiene_lib._runtime import engine
from hygiene_lib.cli_scan import load_cli_policy
from hygiene_lib.constants import (
    SCHEMA_VERSION,
    HygieneError,
)
from hygiene_lib.handoff_verify import handoff_verify_blocks
from hygiene_lib.inventory_run import run_inventory
from hygiene_lib.plan_validation import inline_plan, validate_handoff_paths
from hygiene_lib.state_io import (
    catalog_paths,
    catalog_target_is_positional,
    emit,
    load_json,
    write_text_atomic,
)
from hygiene_lib.vcs_evidence import validate_vcs_evidence

_PARSER_VALUE_TYPES = {"int": int}
_EXIT_BLOCKED_PREVIEW = 3
_CATALOG_COMPLETE_NOTE = (
    "A catalog record is a hint. It does not authorize deletion, "
    "skip a preview, or shorten approval. Report new_or_changed "
    "first, then one line per unchanged entry, then every "
    "uncataloged in-scope entry, and end with the questions."
)


def _add_flag(command: argparse._ActionsContainer, flag: engine_grammar.Flag) -> None:
    options: dict[str, Any] = {}
    if flag.help is not None:
        options["help"] = flag.help
    if not flag.takes_value:
        command.add_argument(flag.name, action="store_true", **options)
        return
    if flag.metavar is not None:
        options["metavar"] = flag.metavar
    if flag.repeatable:
        command.add_argument(
            flag.name, action="append", default=[], required=flag.required, **options
        )
        return
    if flag.choices is not None:
        options["choices"] = sorted(flag.choices)
    if flag.value_type is not None:
        options["type"] = _PARSER_VALUE_TYPES[flag.value_type]
    command.add_argument(flag.name, required=flag.required, **options)


def build_parser(description: str | None = None) -> argparse.ArgumentParser:
    """The engine's CLI, derived from the one grammar the guard also enforces."""
    parser = argparse.ArgumentParser(description=description)
    subparsers = parser.add_subparsers(dest="command", required=True)
    for spec in engine_grammar.SUBCOMMANDS:
        options: dict[str, Any] = {}
        if spec.help is not None:
            options["help"] = spec.help
        command = subparsers.add_parser(spec.name, **options)
        containers: dict[str, argparse._ActionsContainer] = {}
        for group in spec.one_of:
            exclusive = command.add_mutually_exclusive_group(required=True)
            containers.update(dict.fromkeys(group, exclusive))
        for flag in spec.flags:
            _add_flag(containers.get(flag.name, command), flag)
    return parser


def handle_inventory_command(args: argparse.Namespace) -> int:
    policy = load_cli_policy(args)
    return run_inventory(args.target, args.deep, policy)


def handle_catalog_command(args: argparse.Namespace, snapshot: dict[str, Any]) -> int:
    entries = snapshot.get("entries")
    valid_snapshot = (
        isinstance(snapshot.get("target"), str)
        and isinstance(entries, list)
        and all(
            isinstance(entry, dict) and isinstance(entry.get("path"), str)
            for entry in entries
        )
    )
    if not valid_snapshot:
        raise HygieneError(
            "catalog needs a scan snapshot whose entries each have a path"
        )
    if snapshot.get("inventory_mode") == "sizes-only":
        raise HygieneError(
            "sizes-only snapshot has no entries to catalog; scan without --sizes-only"
        )
    json_path, markdown_path = catalog_paths()
    json_path.parent.mkdir(parents=True, exist_ok=True)
    findings = (
        load_json(Path(args.findings)).get("records", []) if args.findings else []
    )
    answers = load_json(Path(args.answers)).get("answers", []) if args.answers else []
    if not isinstance(findings, list) or not isinstance(answers, list):
        raise HygieneError("catalog findings and answers must be arrays")
    merged, report = investigated_catalog.sync_catalog(
        snapshot,
        load_json(json_path) if json_path.is_file() else None,
        investigated_catalog.SyncInputs(
            findings=findings,
            answers=answers,
            run_id=args.run_id,
            positional=catalog_target_is_positional(snapshot),
        ),
    )
    write_text_atomic(json_path, json.dumps(merged, indent=2, sort_keys=True) + "\n")
    write_text_atomic(
        markdown_path, investigated_catalog.render_markdown(merged, report)
    )
    return emit(
        {
            "status": "catalog-complete",
            "catalog": str(json_path),
            "rendered": str(markdown_path),
            "records": len(merged["records"]),
            **report,
            "note": _CATALOG_COMPLETE_NOTE,
        }
    )


def handle_handoff_verify_command(
    args: argparse.Namespace, snapshot: dict[str, Any]
) -> int:
    approved = validate_handoff_paths(
        {"version": SCHEMA_VERSION, "paths": args.path}
        if args.path
        else engine.load_input_json(args.paths),
        engine.entry_map(snapshot),
    )
    vcs_evidence = (
        validate_vcs_evidence(engine.load_input_json(args.vcs_evidence), approved)
        if args.vcs_evidence
        else None
    )
    result = engine.handoff_verify(snapshot, approved, vcs_evidence)
    return emit(result, _EXIT_BLOCKED_PREVIEW if handoff_verify_blocks(result) else 0)


def resolve_preview_plan(
    args: argparse.Namespace, snapshot: dict[str, Any]
) -> tuple[dict[str, Any], Path, bool]:
    inline = args.command == "preview" and bool(args.path or args.tier)
    if inline:
        plan, plan_path = inline_plan(
            args.snapshot, args.tier, args.path, engine.entry_map(snapshot)
        )
        return plan, plan_path, True
    plan = engine.load_input_json(args.plan)
    plan_path = Path(args.plan).expanduser().resolve(strict=False)
    return plan, plan_path, False
