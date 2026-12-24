#!/usr/bin/env python3

from __future__ import annotations

import sys
from pathlib import Path

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
from digest_fences import (  # noqa: E402  # outside-limit: sys.dont_write_bytecode works only when it is set before the import
    Failures,
    extract_fences,
    find_section,
    is_none_section,
    parse_gate_args,
    payload_in_source,
    preview_payload,
    read_text,
    run_gate,
)

PROG = "check-snippets"


def check_digest(path: str, source: str, failures: Failures) -> int:
    text = read_text(path, PROG, "digest")
    found = find_section(text, "Prompt snippets")
    if found is None:
        failures.add(
            f"{path}: no '## Prompt snippets' heading. This is the section "
            f"no prior gate parsed; absence is a failure, not a skip."
        )
        return 0
    _title, body, heading_line = found
    if is_none_section(body):
        return 0
    if not body.strip():
        failures.add(
            f"{path}: Prompt snippets body is blank. A recognized "
            f"none-marker is the only legal empty form; silence is not "
            f"an assertion."
        )
        return 0
    try:
        fences = extract_fences(body, start_line=heading_line + 1)
    except ValueError as exc:
        failures.add(f"{path}: {exc}")
        return 0
    if not fences:
        failures.add(
            f"{path}: Prompt snippets has non-empty content but parsed "
            f"ZERO fences. Unparsed section content is the attack surface "
            f"(fabricated-from-recall snippets shipped here). Use a "
            f"column-0 fence or a recognized none-marker."
        )
        return 0

    exercised = 0
    for fence in fences:
        label = f"{path}: snippet fence at line {fence.start_line}"
        if fence.indented:
            failures.add(
                f"{label}: opener is indented. Indented-fence corruption "
                f"is a defect; this gate does not strip indent to pass."
            )
            continue
        if fence.payload == "":
            failures.add(
                f"{label}: payload is empty. An unfinished placeholder "
                f"is not a snippet."
            )
            continue
        if not payload_in_source(fence.payload, source):
            shown = preview_payload(fence.payload)
            failures.add(
                f"{label}: payload is not an exact contiguous substring "
                f"of the source (no strip applied). Payload starts "
                f"{shown!r}."
            )
            continue
        exercised += 1
    return exercised


def main(argv: list[str] | None = None) -> int:
    args = parse_gate_args(
        PROG, "Gate Prompt-snippets fence payloads against the source.", argv
    )
    source = read_text(args.source, PROG, "source")
    failures = Failures(PROG)
    exercised = 0
    for path in args.digests:
        exercised += check_digest(path, source, failures)

    if failures.items:
        failures.report_suppressed()
        print(
            f"{PROG}: FAILED -- {len(failures.items)} failure(s) across "
            f"{len(args.digests)} digest(s); {exercised} snippet fence(s) "
            f"matched the source exactly."
        )
        return 1

    print(
        f"{PROG}: PASS -- exercised: source {args.source!r}, "
        f"{len(args.digests)} digest(s), {exercised} Prompt-snippets fence "
        f"payload(s) compared as exact contiguous source substrings with "
        f"NO per-line strip. Checked: Prompt snippets heading present, "
        f"each fence column-0 and in-source (or a recognized none-marker). "
        f"Nothing outside Prompt snippets / fence payloads was checked."
    )
    return 0


if __name__ == "__main__":
    run_gate(PROG, main)
