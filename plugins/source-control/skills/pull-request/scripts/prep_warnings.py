#!/usr/bin/env python3
"""Prep's advisory warnings, run through prep-warnings.sh before the first push.

Reads the working tree against the merge base of `--base` and HEAD (committed,
staged, unstaged and untracked changes alike) and prints one line per finding:

  skill-cut <path>: an existing SKILL.md or agent body loses lines and no file
    under its eval home is added or changed in the same diff (a deletion is no
    evidence): the skill's `evals/` for a
    SKILL.md, the plugin's `evals/` for an agent body. The skill criteria ship
    a cut only with eval evidence of no loss.
  protected-path <path>: a changed path on the floor's person-held globs
    (`diff_risk.Floor.high`, with the `merge.diff-check.floor-paths` rows at
    `--base`) or the configured `merge.diff-check.denied-paths`
    (`--denied-path`), or with a
    segment `diff_risk.normalize_path` calls unsafe, which the guarded
    merge holds for a person, or a plugin or marketplace manifest
    (`diff_risk.is_manifest_path`), which it compares base against head.
    The path rules are imported from diff_risk, never restated.
  note: a configured denied-path set the merge cannot read, so it matches only
    the floor; or `floor-paths` rows the merge refuses, so only the built-in
    floor matches.

Exit 0 when read, whatever it found; 2 when git cannot read the diff.
"""

from __future__ import annotations

import argparse
import shutil
import subprocess
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "babysit-prs" / "scripts"))
import babysit_merge_policy as policy
import diff_risk as risk


class GitError(Exception):
    pass


def git(*args: str) -> str:
    git_bin = shutil.which("git")
    if git_bin is None:
        raise GitError("git executable not found on PATH")
    proc = subprocess.run(  # noqa: S603 -- runs resolved git executable with trusted subcommands
        [git_bin, *args], capture_output=True, encoding="utf-8", errors="replace"
    )
    if proc.returncode != 0:
        raise GitError(f"git {args[0]} exited {proc.returncode}: {proc.stderr.strip()}")
    return proc.stdout


def changes(base: str) -> dict[str, tuple[str, int]]:
    """Each changed path -> (status letter, removed lines)."""
    merge_base = git("merge-base", base, "HEAD").strip()
    found: dict[str, tuple[str, int]] = {}
    names = git("diff", "-z", "--no-renames", "--name-status", merge_base, "--").split(
        "\0"
    )
    for status, path in zip(names[0::2], names[1::2], strict=False):
        found[path] = (status[:1], 0)
    for record in git(
        "diff", "-z", "--no-renames", "--numstat", merge_base, "--"
    ).split("\0"):
        parts = record.split("\t", 2)
        if len(parts) == 3 and parts[2] in found:
            removed = int(parts[1]) if parts[1].isdigit() else 0
            found[parts[2]] = (found[parts[2]][0], removed)
    for path in git("ls-files", "-z", "--others", "--exclude-standard").split("\0"):
        if path:
            found.setdefault(path, ("A", 0))
    return found


def eval_home(path: str) -> str | None:
    """The eval directory a cut to `path` needs evidence in, None when `path`
    is no SKILL.md or agent body."""
    parts = path.split("/")
    if parts[0] != "plugins":
        return None
    if len(parts) == 5 and parts[2] == "skills" and parts[4] == "SKILL.md":
        return "/".join(parts[:4]) + "/evals/"
    if len(parts) == 4 and parts[2] == "agents" and parts[3].endswith(".md"):
        return f"plugins/{parts[1]}/evals/"
    return None


def skill_cuts(found: dict[str, tuple[str, int]]) -> list[str]:
    lines = []
    for path, (status, removed) in sorted(found.items()):
        home = eval_home(path)
        if home is None or status == "A" or removed == 0:
            continue
        if not any(
            other.startswith(home) and found[other][0] != "D" for other in found
        ):
            lines.append(
                f"skill-cut {path}: {removed} line(s) removed with no file added or"
                f" changed under {home}; a cut ships only with eval evidence of no loss"
            )
    return lines


def floor_at(base: str) -> tuple[risk.Floor, list[str]]:
    """The effective floor at `base`, where the guarded merge reads it, and a
    note when its `floor-paths` rows cannot be used."""
    try:
        text = git("show", f"{base}:{policy.CONFIG_PATH}")
    except GitError:
        return risk.floor_for(), []
    try:
        return risk.floor_for(policy.floor_paths_in(text)), []
    except (risk.FloorRowError, policy.PolicyReadError) as exc:
        return risk.floor_for(), [f"note: {exc}; only the built-in floor is matched"]


def protected_paths(
    paths: list[str], denied: list[str], floor: risk.Floor
) -> list[str]:
    problems: list[str] = []
    configured = risk._readable_globs(denied, problems)
    lines = [f"note: {problem}; only the floor is matched" for problem in problems]
    patterns = tuple(dict.fromkeys((*floor.high, *configured)))
    for path in sorted(paths):
        normalized, safe = risk.normalize_path(path)
        hits = [f"high-path:{p}" for p in patterns if risk.glob_match(p, normalized)]
        if not safe:
            hits.insert(0, risk.UNSAFE_PATH_CODE)
        if hits:
            lines.append(
                f"protected-path {path}: the guarded merge holds it for a person"
                f" ({'; '.join(hits)})"
            )
        elif risk.is_manifest_path(normalized):
            lines.append(
                f"protected-path {path}: a manifest the guarded merge compares base"
                " against head, holding it when an executable key or plugin entry"
                " changes"
            )
    return lines


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Prep's advisory warnings.")
    parser.add_argument("--base", required=True)
    parser.add_argument("--denied-path", action="append", default=[])
    args = parser.parse_args(argv)
    try:
        found = changes(args.base)
    except GitError as exc:
        print(f"prep-warnings: {exc}", file=sys.stderr)
        return 2
    floor, notes = floor_at(args.base)
    for line in [
        *notes,
        *skill_cuts(found),
        *protected_paths(list(found), args.denied_path, floor),
    ]:
        print(line)
    return 0


if __name__ == "__main__":
    sys.exit(main())
