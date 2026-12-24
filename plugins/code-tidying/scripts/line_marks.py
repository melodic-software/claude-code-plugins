from __future__ import annotations

import re
from typing import Any

GO_CGO_EXPORT = re.compile(r"//export (\S+)$")
GO_FUNCTION_NAME = re.compile(r"func\s+(?:\([^)]*\)\s*)?(\w+)")


def mark_docstrings(docstrings: list[Any], source: list[str], lines: list[Any]) -> None:
    for node in docstrings:
        for n in range(node.lineno, node.end_lineno + 1):
            if not lines[n].doc:
                _mark_string(lines[n], *_split_at(node, n, source[n - 1]))


def _split_at(node: Any, n: int, text: str) -> tuple[str, str]:
    raw = text.encode()
    start = node.col_offset if n == node.lineno else 0
    end = node.end_col_offset if n == node.end_lineno else len(raw)
    around = raw[:start] + raw[end:]
    return raw[start:end].decode(), around.decode()


def _mark_string(line: Any, text: str, around: str) -> None:
    if line.comment:
        text = text.partition(line.comment)[0]
        around = around.partition(line.comment)[0]
    line.comment = f"{text.strip()} {line.comment}".strip()
    line.code = bool(around.strip())
    line.covered = line.doc = True


def mark_cgo_exports(
    source: list[str], lines: list[Any], run_of: dict[int, list[int]]
) -> None:
    for n, run in run_of.items():
        export = GO_CGO_EXPORT.match(lines[n].comment)
        if not export or lines[n].code or run[-1] >= len(source):
            continue
        function = GO_FUNCTION_NAME.match(source[run[-1]])
        lines[n].cgo_export = bool(function) and function[1] == export[1]
