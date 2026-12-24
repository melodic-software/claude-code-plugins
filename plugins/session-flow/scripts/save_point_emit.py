from __future__ import annotations

import argparse
import json
import re
import sys
import textwrap
from dataclasses import dataclass
from pathlib import Path

from handoff_chain import HOP_FILE_SHAPES, journey, read_chain, trim_blank
from handoff_fit import REOPEN_PREFIX
from save_point_chain import _readable_link, load_handoff
from save_point_doc import Doc, RefusedError, _posix, _same_file
from save_point_launch import RelayRequest, _emit_launch, _emit_relay
from save_point_retire import _cap_state, _size_finding
from save_point_schema import (
    COPY_LINE,
    FILL_MARK,
    GOAL_COPY_LINE,
    MD_COPY_LINE,
    MD_GOAL_CONFIRM,
    MD_GOAL_COPY_LINE,
    MD_GOAL_LEAD,
    MOBILE_WIDTH,
    RAIL_RE,
    READ_CAP_BYTES,
)
from save_point_standing import _directive_paths


@dataclass(frozen=True)
class EmitOptions:
    mode: str = "rails"
    notice: bool = False
    shell: str | None = None
    relay: RelayRequest | None = None


def cmd_read(args: argparse.Namespace) -> int:
    link = _readable_link(args.file)
    body = link.section(args.section)
    if body is None:
        held = any(title == args.section for title, _ in link.sections)
        raise RefusedError(
            1,
            f"'## {args.section}' points at an archive file or heading that is not on disk: {_posix(link.path)}"
            if held
            else f"no '## {args.section}' section: {_posix(link.path)}",
        )
    sys.stdout.write("\n".join(trim_blank(body)) + "\n")
    return 0


def cmd_chain(args: argparse.Namespace) -> int:
    link = _readable_link(args.file)
    chain = read_chain(link.path)
    walk = journey(link.path, chain=chain)
    report = {
        "file": _posix(link.path),
        "stop": chain.stop,
        "links": [
            {
                "file": _posix(x.path),
                "status": x.status,
                "shape": x.shape,
                "hop": x.hop,
                **{
                    key: x.frontmatter.get(key)
                    for key in (
                        "session_id",
                        "date",
                        "topic",
                        "previous_handoff",
                        "previous_status",
                        "chain_root",
                    )
                },
                "hop_files": [_posix(p) for p in x.hop_files],
            }
            for x in chain.links
        ],
        "hops": [
            {
                "hop": hop.hop,
                "session_id": hop.session_id,
                "date": hop.date,
                "file": hop.file,
                "source": _posix(hop.source),
                "sections": hop.sections,
            }
            for hop in walk.hops
        ],
        "session_ids": walk.session_ids,
    }
    if args.json:
        print(json.dumps(report, indent=2, ensure_ascii=False))
        return 0
    for x in report["links"]:
        print(f"{x['status']}\thop {x['hop']}\t{x['session_id']}\t{x['file']}")
    for hop in report["hops"]:
        print(f"hop {hop['hop']}\t{hop['session_id']}\t{hop['source']}")
    return 0


def _emit_size_notice(doc: Doc) -> str | None:
    verdict = _size_finding(doc, "this hop's file")
    if not verdict:
        return None
    if not (
        verdict[0] in ("UNVALIDATED", "OVER-CAP") or _cap_state(doc)[0] > READ_CAP_BYTES
    ):
        return None
    level, message = verdict
    tail = (
        "the file was not validated"
        if level == "UNVALIDATED"
        else "`validate` fails it"
    )
    head = message if message.startswith(f"{level}:") else f"{level}: {message}"
    return f"{head}; {tail}; the prompt is emitted"


def _rewrite_emit_lines(doc: Doc, body: list[str], notices: list[str]) -> list[str]:
    path = doc.path
    real = _posix(path)
    held = doc.frontmatter.get("standing_rules")
    out: list[str] = []
    for line in trim_blank(body):
        if line.startswith("Read @"):
            standing, stored = _directive_paths(line)
            if standing is not None and held:
                real_standing = _posix(path.parent / held)
                if not _same_file(standing, path.parent / held):
                    notices.append(
                        f"WARN: stored standing-rules path {standing} is not this chain's; substituting {real_standing} on stdout only (file untouched)"
                    )
                    line = line.replace("@" + standing, "@" + real_standing, 1)
            if not _same_file(stored, path):
                notices.append(
                    f"WARN: stored 'Read @' path {stored} is not this file; substituting {real} on stdout only (file untouched)"
                )
                line = line.replace("@" + stored, "@" + real, 1)
        out.append(line)
    return out


def _apply_emit_launch(out: list[str], doc: Doc, options: EmitOptions) -> str | None:
    markdown = options.mode in ("markdown", "mobile")
    try:
        if options.relay is not None:
            _emit_relay(out, doc, options.shell, markdown, options.relay)
        else:
            _emit_launch(out, doc, options.shell, markdown)
    except ValueError as exc:
        out[:0] = [
            f"No launch command: {exc}. Start the new session by hand with the copy region below."
        ]
        return str(exc)
    return None


def _format_emit_output(out: list[str], mode: str) -> list[str]:
    if mode == "mobile":
        return _mobile_prompt(out)
    if mode == "markdown":
        return _markdown_prompt(out)
    return out


def cmd_emit(args: argparse.Namespace) -> int:
    relay = RelayRequest(args.checkout, args.start_command) if args.relay else None
    emit_handoff(args.file, EmitOptions(args.format, True, args.shell, relay))
    return 0


def emit_handoff(file: str | Path, options: EmitOptions) -> None:
    doc, _ = load_handoff(str(file))
    path = doc.path
    if any(FILL_MARK in line for line in doc.lines):
        raise RefusedError(
            1,
            f"unfinished skeleton (a {FILL_MARK} slot remains); never emitted: {_posix(path)}",
        )
    body = doc.section("Resume prompt")
    if body is None:
        if doc.shape in (None, 1):
            raise RefusedError(
                1,
                f"shape 1 handoff has no '## Resume prompt' section (legacy file, never rewritten): {_posix(path)}",
            )
        raise RefusedError(1, f"'## Resume prompt' section absent: {_posix(path)}")
    notices: list[str] = []
    if doc.shape in HOP_FILE_SHAPES and options.notice:
        size_notice = _emit_size_notice(doc)
        if size_notice:
            notices.append(size_notice)
    out = _rewrite_emit_lines(doc, body, notices)
    launch_error = _apply_emit_launch(out, doc, options)
    for notice in notices:
        print(notice, file=sys.stderr)
    sys.stdout.write("\n".join(_format_emit_output(out, options.mode)) + "\n")
    if launch_error:
        raise RefusedError(1, launch_error)


def emit_written(path: Path, options: EmitOptions) -> None:
    try:
        emit_handoff(path, options)
    except RefusedError as refused:
        refused.report()


def _markdown_prompt(lines: list[str]) -> list[str]:
    swap = {COPY_LINE: MD_COPY_LINE, GOAL_COPY_LINE: MD_GOAL_COPY_LINE}
    out: list[str] = []
    i = 0
    while i < len(lines):
        line = lines[i]
        if RAIL_RE.match(line):
            end = next(
                (j for j in range(i + 1, len(lines)) if RAIL_RE.match(lines[j])), None
            )
            if end is not None:
                region = lines[i + 1 : end]
                runs = [len(m) for text in region for m in re.findall(r"`+", text)]
                fence = "`" * max(3, max(runs, default=0) + 1)
                out += [fence + "text", *region, fence]
                i = end + 1
                continue
        out.append(swap.get(line, line))
        i += 1
    return out


def _mobile_prompt(lines: list[str]) -> list[str]:
    kept = [line for line in lines if not line.startswith(REOPEN_PREFIX)]
    wrapped: list[str] = []
    region: list[str] | None = None
    for line in kept:
        if not RAIL_RE.match(line):
            (wrapped if region is None else region).append(line)
            continue
        if region is None:
            region = []
        else:
            wrapped += _mobile_region(region)
            region = None
        wrapped.append(line)
    wrapped += region or []
    out: list[str] = []
    confirm_pending = False
    fence: str | None = None
    for line in _markdown_prompt(wrapped):
        if line == MD_GOAL_COPY_LINE:
            out.append(MD_GOAL_LEAD)
            confirm_pending = True
            continue
        out.append(line)
        if confirm_pending and fence is None and re.fullmatch(r"`{3,}text", line):
            fence = line[: -len("text")]
        elif fence is not None and line == fence:
            out += ["", f"{MD_GOAL_CONFIRM}."]
            confirm_pending, fence = False, None
    return out


def _mobile_region(lines: list[str]) -> list[str]:
    body = [line for line in lines if line.strip()]
    closing = body[-1] if body and body[-1].startswith("Read @") else None
    out: list[str] = []
    headlines = False
    for line in lines:
        headlines = headlines or line == "Next:"
        whole = headlines or line is closing
        out += [line] if whole else _mobile_wrap(line)
    return out


def _mobile_wrap(line: str) -> list[str]:
    if "://" in line or line.startswith(("Prior session:", "Handoff origin:")):
        return [line]
    head: list[str] = []
    if line.startswith("Read @") and "," in line:
        cut = line.index(",") + 1
        head, line = [line[:cut]], line[cut:].strip()
    if not line:
        return head
    parts = textwrap.wrap(
        line, MOBILE_WIDTH, break_long_words=False, break_on_hyphens=False
    )
    return head + (parts or [line])
