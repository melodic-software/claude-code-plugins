#!/usr/bin/env python3
"""Print each hook object in skill and agent frontmatter as `kind<TAB>file<TAB>line<TAB>detail`.

Kinds: V exec form with a sequence `args`; N exec form with any other `args`; S shell form;
X frontmatter that could not be read. Exit codes: 0 scanned; 2 usage, or PyYAML is missing.
"""

import os
import pathlib
import sys

try:
    import yaml
except ModuleNotFoundError:
    print(
        "check-hook-exec-form: PyYAML is required to read skill/agent frontmatter "
        "but is not installed (pip install pyyaml; CI pins it in "
        ".github/requirements-ci.txt)",
        file=sys.stderr,
    )
    sys.exit(2)

FRONTMATTER_OPEN = "---"
FRONTMATTER_CLOSE = ("---", "...")
FIRST_BODY_LINE = 2


def emit(kind: str, path: str, line: int, detail: str) -> None:
    flat = detail.replace("\t", " ").replace("\r", "").replace("\n", " ").strip()
    print(f"{kind}\t{path}\t{line}\t{flat}")


def frontmatter_of(text: str) -> str | None:
    lines = text.split("\n")
    if lines[0].rstrip("\r") != FRONTMATTER_OPEN:
        return None
    for index in range(1, len(lines)):
        if lines[index].rstrip("\r") in FRONTMATTER_CLOSE:
            return "\n".join(lines[1:index])
    return None


def merge_targets(value_node):
    candidates = (
        value_node.value if isinstance(value_node, yaml.SequenceNode) else [value_node]
    )
    return [source for source in candidates if isinstance(source, yaml.MappingNode)]


def mapping_entries(node, seen):
    explicit = {}
    merged = {}
    for key_node, value_node in node.value:
        key = getattr(key_node, "value", None)
        if not isinstance(key, str):
            continue
        if key == "<<":
            for source in merge_targets(value_node):
                if id(source) in seen:
                    continue
                seen.add(id(source))
                for merged_key, merged_value, _ in mapping_entries(source, seen):
                    merged.setdefault(merged_key, merged_value)
                seen.discard(id(source))
            continue
        explicit[key] = (value_node, key_node)
    for key, (value_node, key_node) in explicit.items():
        yield key, value_node, key_node
    for key, value_node in merged.items():
        if key not in explicit:
            yield key, value_node, node


def duplicate_keys(node):
    first = set()
    repeated = []
    for key_node, _ in node.value:
        key = getattr(key_node, "value", None)
        if not isinstance(key, str) or key == "<<":
            continue
        if key in first:
            repeated.append((key, key_node))
        else:
            first.add(key)
    return repeated


def merge_sources(node, seen):
    for key_node, value_node in node.value:
        if getattr(key_node, "value", None) != "<<":
            continue
        for source in merge_targets(value_node):
            if id(source) in seen:
                continue
            seen.add(id(source))
            yield source
            yield from merge_sources(source, seen)


def scan_node(node, path: str, seen: set) -> None:
    if node is None or id(node) in seen:
        return
    seen.add(id(node))
    if isinstance(node, yaml.SequenceNode):
        for item in node.value:
            scan_node(item, path, seen)
    elif isinstance(node, yaml.MappingNode):
        for source in (node, *merge_sources(node, set())):
            for key, key_node in duplicate_keys(source):
                emit(
                    "X",
                    path,
                    key_node.start_mark.line + FIRST_BODY_LINE,
                    f"duplicate `{key}` key inside the hooks declaration; readers disagree on which wins",
                )
                return
        entries = {
            key: (value, key_node)
            for key, value, key_node in mapping_entries(node, set())
        }
        if "command" in entries:
            command_node, command_key_node = entries["command"]
            line = command_key_node.start_mark.line + FIRST_BODY_LINE
            exec_form = "args" in entries
            if not isinstance(command_node, yaml.ScalarNode):
                form = "an exec-form" if exec_form else "a shell-form"
                emit("X", path, line, f"{form} hook whose `command` is not a scalar")
            elif exec_form:
                args_node, _ = entries["args"]
                kind = "V" if isinstance(args_node, yaml.SequenceNode) else "N"
                emit(kind, path, line, command_node.value)
            else:
                emit("S", path, line, command_node.value)
        for value_node, _ in entries.values():
            scan_node(value_node, path, seen)
    seen.discard(id(node))


def scan_file(path: str) -> None:
    try:
        with pathlib.Path(path).open(encoding="utf-8", errors="strict") as handle:
            text = handle.read()
    except (OSError, UnicodeDecodeError) as error:
        emit(
            "X",
            path,
            1,
            f"could not be read as UTF-8 text ({error.__class__.__name__})",
        )
        return

    body = frontmatter_of(text)
    if body is None:
        return
    try:
        root = yaml.compose(body, Loader=yaml.SafeLoader)
    except yaml.YAMLError as error:
        mark = getattr(error, "problem_mark", None)
        line = mark.line + FIRST_BODY_LINE if mark is not None else FIRST_BODY_LINE
        emit(
            "X",
            path,
            line,
            "the YAML frontmatter does not parse, so this gate cannot clear it",
        )
        return

    if not isinstance(root, yaml.MappingNode):
        return
    for key, key_node in duplicate_keys(root):
        if key == "hooks":
            emit(
                "X",
                path,
                key_node.start_mark.line + FIRST_BODY_LINE,
                "duplicate top-level `hooks` key; readers disagree on which declaration wins",
            )
            return
    for key, value_node, _ in mapping_entries(root, set()):
        if key == "hooks":
            scan_node(value_node, path, set())


def main(argv: list[str]) -> int:
    if len(argv) < 2:
        print(
            "usage: check-hook-exec-form-frontmatter.py <root> [<root> ...]",
            file=sys.stderr,
        )
        return 2
    for root in argv[1:]:
        for directory, dirnames, filenames in os.walk(root):
            dirnames.sort()
            for filename in sorted(filenames):
                if filename.endswith(".md"):
                    scan_file((pathlib.Path(directory) / filename).as_posix())
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
