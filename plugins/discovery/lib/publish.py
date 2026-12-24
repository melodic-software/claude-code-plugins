# GENERATED from lib/publish.py by scripts/sync-shared-copies.sh. Do not edit this copy:
# edit the canonical source, then rerun the script.
from __future__ import annotations

import argparse
import os
import re
import sys
from collections.abc import Iterable
from pathlib import Path

import redact
import transcript_sources

_QUOTED = re.compile(r"'[^']*'|\"[^\"]*\"")
_HOST_PATH = re.compile(r"\bhosts\.\S+")


class PublishError(Exception):
    pass


def _safe(reason: str, extra: list[str]) -> str:
    default = transcript_sources.resolve(None, os.environ)
    masked = _HOST_PATH.sub("hosts.<value>", _QUOTED.sub("<value>", reason))
    return redact.publish_redactor(default, extra=extra).redact(masked)


def publisher(
    sources_file: str,
    identifiers: str = "",
    *,
    rules: Path = redact.RULES_FILE,
    sources: transcript_sources.Sources | None = None,
    allow: Iterable[str] = (),
) -> redact.PublishRedactor:
    extra = [item for item in identifiers.split(",") if item.strip()]
    try:
        sources = transcript_sources.load(sources_file) if sources is None else sources
    except transcript_sources.SourcesError as error:
        reason = str(error).replace(error.file, "the sources file", 1)
        raise PublishError(_safe(f"nothing published: {reason}", extra)) from None
    if sources.warnings:
        raise PublishError(
            _safe("nothing published: the sources file was not found", extra)
        )
    result = redact.publish_redactor(sources, extra=extra, path=rules, allow=allow)
    if result.fail_closed:
        raise PublishError("nothing published: the secret redaction rules did not load")
    return result


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        prog="publish.py",
        description="print stdin through the publish redactor",
        epilog="Exits 2 with the reason on stderr, and prints nothing, when the redactor fails closed.",
    )
    parser.add_argument(
        "--sources-file", default="", help="the transcript_sources_file option"
    )
    parser.add_argument(
        "--redact-identifiers", default="", help="the redact_identifiers option"
    )
    args = parser.parse_args(argv)
    try:
        redactor = publisher(args.sources_file, args.redact_identifiers)
    except PublishError as error:
        print(f"publish: {error}", file=sys.stderr)
        return 2
    sys.stdout.write(redactor.redact(sys.stdin.read()))
    return 0


if __name__ == "__main__":
    sys.exit(main())
