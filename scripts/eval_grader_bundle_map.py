from __future__ import annotations

import collections
from collections.abc import Callable
from dataclasses import dataclass
from pathlib import Path


@dataclass(frozen=True)
class MigratedCopyCheck:
    root: Path
    base_commit: str
    dest: str
    canonical: str
    working_tree: bool


def load_bundle_map(root: Path) -> dict[str, str]:
    manifest = root / "scripts/plugin-bundles.txt"
    if not manifest.is_file():
        return {}
    dest_to_src: dict[str, str] = {}
    by_canonical: dict[str, list[str]] = collections.defaultdict(list)
    for raw_line in manifest.read_text(encoding="utf-8", errors="replace").splitlines():
        line = raw_line.split("#", 1)[0].strip()
        if not line:
            continue
        fields = line.split()
        if len(fields) >= 2:
            dest_to_src[fields[1]] = fields[0]
            by_canonical[fields[0]].append(fields[1])
    for parts_rel in (
        "scripts/plugin-bundle-parts.txt",
        "scripts/shared-copy-parts.txt",
    ):
        parts = root / parts_rel
        if not parts.is_file():
            continue
        for raw_line in parts.read_text(
            encoding="utf-8", errors="replace"
        ).splitlines():
            line = raw_line.split("#", 1)[0].strip()
            if not line:
                continue
            fields = line.split()
            if len(fields) >= 2:
                parent, part_src = fields[0], fields[1]
                part_name = Path(part_src).name
                for parent_dest in by_canonical.get(parent, ()):
                    dest_to_src[
                        f"{Path(parent_dest).parent.as_posix()}/{part_name}"
                    ] = part_src
    return dest_to_src


def _is_banner_pair(lines: list[str], index: int) -> bool:
    return (
        len(lines) >= index + 2
        and "GENERATED from " in lines[index]
        and "edit the canonical source" in lines[index + 1]
    )


def _strip_markdown_banner(lines: list[str]) -> str:
    if lines[0].rstrip("\r\n") == "---":
        close = next(
            (i for i in range(1, len(lines)) if lines[i].rstrip("\r\n") == "---"),
            None,
        )
        if close is not None:
            banner_at = close + 1
            if (
                banner_at < len(lines)
                and lines[banner_at] in ("\n", "\r\n")
                and _is_banner_pair(lines, banner_at + 1)
            ):
                return "".join(lines[:banner_at] + lines[banner_at + 3 :])
            if _is_banner_pair(lines, banner_at):
                return "".join(lines[:banner_at] + lines[banner_at + 2 :])
    if _is_banner_pair(lines, 0):
        drop = 3 if len(lines) >= 3 and lines[2] in ("\n", "\r\n") else 2
        return "".join(lines[drop:])
    return "".join(lines)


def strip_generated_banner(text: str, rel_path: str = "") -> str:
    lines = text.splitlines(keepends=True)
    if not lines:
        return text
    suffix = Path(rel_path).suffix.lower()
    if suffix == ".json":
        return text
    if suffix == ".md":
        return _strip_markdown_banner(lines)
    if suffix == ".html":
        start = 1 if lines[0].lower().startswith("<!doctype ") else 0
        if _is_banner_pair(lines, start):
            return "".join(lines[:start] + lines[start + 2 :])
        return text
    if suffix == ".css":
        if _is_banner_pair(lines, 0):
            return "".join(lines[2:])
        return text
    start = 1 if lines[0].startswith("#!") else 0
    if _is_banner_pair(lines, start):
        return "".join(lines[:start] + lines[start + 2 :])
    return text


def is_unchanged_migrated_copy(
    check: MigratedCopyCheck,
    run_git: Callable[..., bytes],
) -> bool:
    base_raw = run_git(
        check.root, ["show", f"{check.base_commit}:{check.dest}"], check=False
    )
    if not base_raw:
        return False
    if check.working_tree:
        head_file = check.root / check.canonical
        if not head_file.is_file():
            return False
        head_text = head_file.read_text(encoding="utf-8", errors="replace")
    else:
        head_raw = run_git(check.root, ["show", f"HEAD:{check.canonical}"], check=False)
        if not head_raw:
            return False
        head_text = head_raw.decode("utf-8", errors="replace")
    base_text = strip_generated_banner(
        base_raw.decode("utf-8", errors="replace"), check.dest
    )
    return base_text == head_text
