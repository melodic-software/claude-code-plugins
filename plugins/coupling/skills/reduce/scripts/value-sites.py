#!/usr/bin/env python3
"""Find and substitute every site that states one value, for coupling:reduce change mode.

Usage:
  value-sites.py find --old V [--root DIR] [--format tsv|summary|json] [PATH...]
  value-sites.py apply --old V --new W [--root DIR] [--allow-fixture] SITE...
  value-sites.py rules

find reads tracked files (`git -C DIR ls-files`, optionally restricted to PATH
prefixes; `.` means the whole root) and never writes. A file is skipped, not
read, when it has a NUL byte in the first 8 KiB (`binary`), starts with a
UTF-16 or UTF-32 byte-order mark (`utf-16`, `utf-32`), or resolves to a
location outside the root (`outside-root`). The value is searched in these
forms, each a `form` tag:

  exact    the value as given
  swap     `/` and `\\` swapped
  doubled  the backslash spelling with each `\\` doubled (JSON, string escapes)
  msys     `/x/p` for a drive-plus-path value `X:\\p` or `X:/p`
  wsl      `/mnt/x/p` for the same
  case:T   form T above matched only with case folded, reported only where no
           exact-case match took the span

A value starting (ending) with a word character does not match after (before)
another word character, and no match ends before `~` and a digit (`DATA~1`
is an 8.3 short name, another directory); an msys or wsl form does not match
after a word character or one of `/.-~`, so a URL path is not a drive path.
Every filename and path-segment rule compares case-insensitively. Overlapping
matches resolve longest first, once.

tsv rows: class, path, line, col, form, reason, anchor, text (tab separated;
in text, a trailing CR is dropped, a tab is written `\\t`, and every other
byte below 0x20 and DEL as `\\xNN`, and U+0085, U+2028, U+2029 and the bidi
controls U+202A-U+202E and U+2066-U+2069 as `\\uXXXX`). anchor is the first 12 hex digits of the
SHA-256 of prev, line and next joined by LF: the line and its two neighbors,
each without a trailing CR, an empty string past either end of the file, and
no UTF-8 BOM on line 1. A skipped file is a row `skip<TAB>path<TAB>reason`.
Class is decided on the path resolved relative to the resolved root by the
RULES table, first rule wins: generated (marker in the first 5 lines),
protected (CI, agent settings, hooks, lint configs, migrations, lock files),
fixture, record, contract, unknown (a name matching no text allow-list
pattern), else setup; `reason` is the rule's `kind:pattern`. The rules are a
deny-list; a file kind the script does not know is denied by default rather
than treated as setup. `rules` prints every rule as
`class<TAB>kind<TAB>pattern` in the order classify applies them.
summary lines: `file<TAB>path<TAB>n`, `class<TAB>name<TAB>n`, `sites: n`,
`skipped: n`.
json output: a JSON array of objects with the same fields as the TSV rows
(`class`, `path`, `line`, `col`, `form`, `reason`, `anchor`, `text` for sites;
`class: "skip"`, `path`, `reason` for skipped files).

apply takes SITE as `path:line:col:anchor`, copied from a find row; a bare
`path:line` is a usage error. A SITE must name a tracked file inside the root
that is not a symlink or a hardlink; sites naming one file two ways (`./`,
`..`, or a different case on a case-insensitive filesystem) are one file and
one write. For each site it re-reads the file, re-derives class and matches,
requires the line's anchor to equal the given one and a match of the value to
start at col, and replaces that one match with W in its form (a `case:T` match
gets W in form T). Several matches on one line are several sites. Bytes outside
the matches, CRLF and a BOM included, are kept. Refusals are all-or-nothing: if
any site is refused (outside the root, untracked, missing, a symlink or
hardlink; a binary, UTF-16 or UTF-32 file; line past the end, anchor mismatch
or no match at col; class record, contract, generated, protected or unknown;
fixture without --allow-fixture; W has no spelling for a matched form; the
file's control-byte count would change; a target not writable) nothing is
written. Each file is written to a temp file in its own directory and moved
over the original; if any write fails, this run's temp files are removed, every
file already replaced gets its original bytes back, and the exit is 2. Prints
one row per replaced site: `applied<TAB>path<TAB>line<TAB>col<TAB>form<TAB>text`.

Exit: 0 sites found or applied, 1 no sites (find), 2 usage or environment
(bad arguments, non-git root, unreadable file, failed write), 3 apply refused
(a SITE path that does not exist is refused as untracked, not exit 2).
"""

from __future__ import annotations

import argparse
import fnmatch
import hashlib
import io
import json
import os
import posixpath
import re
import shutil
import stat
import subprocess
import sys
import tempfile
from collections import Counter
from pathlib import Path

_GIT = shutil.which("git") or "git"

BOM = "\ufeff"
DRIVE_PATH = re.compile(r"^([A-Za-z]):[\\/](.+)$")
ANCHOR = re.compile(r"^[0-9a-f]{12}$")
WIDE_BOMS = (
    (b"\xff\xfe\x00\x00", "utf-32"),
    (b"\x00\x00\xfe\xff", "utf-32"),
    (b"\xff\xfe", "utf-16"),
    (b"\xfe\xff", "utf-16"),
)
GENERATED_MARKERS = (
    "@generated",
    "do not edit",
    "auto-generated",
    "autogenerated",
    "generated by",
)
PROTECTED_SEGMENTS = (
    ".github",
    ".gitlab",
    ".azure-pipelines",
    ".claude",
    ".husky",
    ".githooks",
    ".circleci",
    ".buildkite",
    ".woodpecker",
    ".gitea",
    ".forgejo",
    ".semaphore",
    ".tekton",
    ".vscode",
    "migrations",
    "migration",
    "migrate",
    "alembic",
    "drizzle",
    "flyway",
)
PROTECTED_NAMES = (
    "hooks.json",
    ".gitlab-ci.yml",
    "azure-pipelines.yml",
    "azure-pipelines.yaml",
    "jenkinsfile",
    ".travis.yml",
    "bitbucket-pipelines.yml",
    ".drone.yml",
    ".drone.y*ml",
    "appveyor.yml",
    "*appveyor.yml",
    "*appveyor.y*ml",
    ".woodpecker.yml",
    ".woodpecker.y*ml",
    "cloudbuild.yaml",
    "cloudbuild.*",
    ".cirrus.y*ml",
    "codecov.y*ml",
    ".mcp.json",
    "ruff.toml",
    ".ruff.toml",
    "_typos.toml",
    ".typos.toml",
    "typos.toml",
    ".pre-commit-config.yaml",
    ".pre-commit-config.y*ml",
    ".pre-commit-hooks.y*ml",
    ".golangci.yml",
    ".golangci.yaml",
    ".golangci.*",
    ".editorconfig",
    ".shellcheckrc",
    ".eslintrc*",
    "eslint.config.*",
    ".markdownlint*",
    ".prettierrc*",
    "prettier.config.*",
    ".flake8",
    ".pylintrc",
    ".stylelintrc*",
    "stylelint.config.*",
    "biome.json",
    "biome.json*",
    ".yamllint*",
    ".rubocop.yml",
    "lefthook.yml",
    "*lefthook.*",
    ".lintstagedrc*",
    "lint-staged.config.*",
    "mypy.ini",
    ".mypy.ini",
    "*.lock",
    "package-lock.json",
    "npm-shrinkwrap.json",
    "pnpm-lock.yaml",
    "go.sum",
    "packages.lock.json",
    "*.lock.json",
    "gradle.lockfile",
    "*.lockfile",
    ".terraform.lock.hcl",
    "conda-lock.yml",
    "buildspec.y*ml",
    "codefresh.y*ml",
    "renovate.json*",
    ".renovaterc*",
    "tslint.*",
    "*rustfmt.toml",
    "*clippy.toml",
    ".swiftlint.y*ml",
    ".hadolint.y*ml",
    "commitlint.config.*",
    ".commitlintrc*",
    "*gitleaks.toml",
    ".semgrep.y*ml",
    "*cspell.json",
    "cspell.config.*",
    "*cspell.y*ml",
    "*dprint.json*",
    "*vale.ini",
)
_TEXT_EXTS = (
    "md",
    "markdown",
    "rst",
    "txt",
    "adoc",
    "sh",
    "bash",
    "zsh",
    "ps1",
    "psm1",
    "psd1",
    "bat",
    "cmd",
    "py",
    "js",
    "mjs",
    "cjs",
    "ts",
    "tsx",
    "jsx",
    "json",
    "jsonc",
    "yaml",
    "yml",
    "toml",
    "ini",
    "cfg",
    "conf",
    "xml",
    "html",
    "htm",
    "css",
    "scss",
    "go",
    "rs",
    "cs",
    "java",
    "kt",
    "rb",
    "php",
    "tf",
    "hcl",
    "sql",
    "env",
    "example",
    "tmpl",
    "template",
    "j2",
    "properties",
    "gradle",
)
TEXT_ALLOW = (
    *(f"*.{ext}" for ext in _TEXT_EXTS),
    "readme",
    "makefile",
    "dockerfile",
)
RULES: tuple[tuple[str, str, str], ...] = (
    *(("generated", "marker", m) for m in GENERATED_MARKERS),
    *(("protected", "segment", s) for s in PROTECTED_SEGMENTS),
    ("protected", "segments", "db/changelog"),
    *(("protected", "name", n) for n in PROTECTED_NAMES),
    ("protected", "root-name", "action.yml"),
    ("protected", "root-name", "action.yaml"),
    *(
        ("fixture", "segment", s)
        for s in ("test", "tests", "__tests__", "fixtures", "testdata", "evals")
    ),
    *(
        ("fixture", "name", n)
        for n in ("*.test.*", "test_*.py", "*_test.*", "*.Tests.ps1")
    ),
    *(
        ("record", "name", f"{p}*")
        for p in (
            "CHANGELOG",
            "CHANGES",
            "NEWS",
            "HISTORY",
            "RELEASE-NOTES",
            "RELEASENOTES",
            "RELEASE_NOTES",
        )
    ),
    *(
        ("record", "segment", s)
        for s in (
            "adr",
            "adrs",
            "decisions",
            "evidence",
            "records",
            "postmortems",
            "retros",
            "incidents",
            "release-notes",
            "changelog.d",
            ".changeset",
        )
    ),
    ("record", "name", "*.log"),
    ("record", "name", "adr-*.md"),
    ("contract", "name", "PLAN.md"),
    ("contract", "name", "BRIEF*"),
    ("contract", "name", "PRD*"),
    *(("contract", "segment", s) for s in ("specs", "rfcs", "proposals")),
    ("contract", "name", "*.schema.json"),
    ("contract", "name", "openapi*"),
    *(("unknown", "extension-allow", p) for p in sorted(TEXT_ALLOW)),
)
CLASSES = (
    "setup",
    "record",
    "contract",
    "fixture",
    "generated",
    "protected",
    "unknown",
)
LOCKED = ("record", "contract", "generated", "protected", "unknown")


class UsageError(Exception):
    pass


def is_word(ch: str) -> bool:
    return ch.isalnum() or ch == "_"


SWAP = str.maketrans({"/": "\\", "\\": "/"})


def swap(s: str) -> str:
    return s.translate(SWAP)


def forms(value: str) -> list[tuple[str, str]]:
    uniq: dict[str, str] = {}
    for tag in ("exact", "swap", "doubled", "msys", "wsl"):
        text = render(tag, value)
        if text is not None:
            uniq.setdefault(text, tag)
    return [(tag, text) for text, tag in uniq.items()]


def render(tag: str, new: str) -> str | None:
    tag = tag.removeprefix("case:")
    if tag == "exact":
        return new
    if tag == "swap":
        return swap(new)
    if tag == "doubled":
        return new.replace("/", "\\").replace("\\", "\\\\")
    m = DRIVE_PATH.match(new)
    if not m:
        return None
    rest = m.group(2).replace("\\", "/")
    prefix = "/" if tag == "msys" else "/mnt/"
    return f"{prefix}{m.group(1).lower()}/{rest}"


def bounded(line: str, start: int, end: int, tag: str) -> bool:
    if (
        tag in ("msys", "wsl")
        and start > 0
        and (is_word(line[start - 1]) or line[start - 1] in "/.-~")
    ):
        return False
    if is_word(line[start]) and start > 0 and is_word(line[start - 1]):
        return False
    if line[end : end + 1] == "~" and line[end + 1 : end + 2].isdigit():
        return False
    return not (is_word(line[end - 1]) and end < len(line) and is_word(line[end]))


def resolve(
    cands: list[tuple[int, int, str]], taken: list[tuple[int, int]]
) -> list[tuple[int, int, str]]:
    kept = []
    for start, end, tag in sorted(cands, key=lambda c: (c[0] - c[1], c[0])):
        if all(end <= s or start >= e for s, e in taken):
            taken.append((start, end))
            kept.append((start, end, tag))
    return kept


def compile_spellings(
    spellings: list[tuple[str, str]],
) -> tuple[
    bool,
    tuple[str, ...],
    list[tuple[str, re.Pattern[str], re.Pattern[str]]],
]:
    lowered = tuple({text.lower() for _, text in spellings})
    ascii_only = all(text.isascii() for text in lowered)
    compiled = [
        (
            tag,
            re.compile(f"(?=({re.escape(text)}))"),
            re.compile(f"(?=({re.escape(text)}))", re.IGNORECASE),
        )
        for tag, text in spellings
    ]
    return ascii_only, lowered, compiled


def matches(
    line: str,
    spellings: list[tuple[str, str]],
    compiled: tuple[
        bool,
        tuple[str, ...],
        list[tuple[str, re.Pattern[str], re.Pattern[str]]],
    ]
    | None = None,
) -> list[tuple[int, int, str]]:
    ascii_only, lowered, patterns = (
        compiled if compiled is not None else compile_spellings(spellings)
    )
    if ascii_only and line.isascii():
        line_lower = line.lower()
        if not any(needle in line_lower for needle in lowered):
            return []
    exact = []
    folded = []
    for tag, exact_re, folded_re in patterns:
        for pat, bucket, out_tag in (
            (exact_re, exact, tag),
            (folded_re, folded, f"case:{tag}"),
        ):
            for m in pat.finditer(line):
                start, end = m.start(1), m.end(1)
                if bounded(line, start, end, tag):
                    bucket.append((start, end, out_tag))
    taken: list[tuple[int, int]] = []
    kept = resolve(exact, taken)
    kept += resolve(folded, taken)
    return sorted(kept)


def fires(kind: str, pat: str, dirs: list[str], name: str, head: str) -> bool:
    pat = pat.lower()
    if kind == "marker":
        return pat in head
    if kind == "segment":
        return pat in dirs
    if kind == "segments":
        segs = pat.split("/")
        return any(
            dirs[i : i + len(segs)] == segs for i in range(len(dirs) - len(segs) + 1)
        )
    if kind == "root-name" and dirs:
        return False
    return fnmatch.fnmatchcase(name, pat)


def classify(rel: str, head: str) -> tuple[str, str]:
    first5 = "\n".join(head.split("\n")[:5]).lower()
    parts = rel.lower().split("/")
    dirs, name = parts[:-1], parts[-1]
    for cls, kind, pat in RULES:
        if kind != "extension-allow" and fires(kind, pat, dirs, name, first5):
            return cls, f"{kind}:{pat}"
    if not any(fnmatch.fnmatchcase(name, p) for p in TEXT_ALLOW):
        return "unknown", "default:unknown-kind"
    return "setup", "default"


def normalize_prefixes(prefixes: list[str]) -> list[str]:
    wanted = [posixpath.normpath(p.replace("\\", "/")) for p in prefixes]
    return [] if "." in wanted else wanted


def matches_prefixes(rel: str, wanted: list[str]) -> bool:
    return not wanted or any(rel == p or rel.startswith(p + "/") for p in wanted)


def tracked(root: Path, prefixes: list[str]) -> list[str]:
    proc = subprocess.run(  # noqa: S603
        [_GIT, "-C", str(root), "ls-files", "-z"], capture_output=True
    )
    if proc.returncode != 0:
        raise UsageError(f"not a git work tree: {root}")
    wanted = normalize_prefixes(prefixes)
    return [
        rel
        for rel in proc.stdout.decode("utf-8", "surrogateescape").split("\0")
        if rel and matches_prefixes(rel, wanted) and (root / rel).is_file()
    ]


ASCII_UNICODE_FOLD: dict[str, str] = {
    "i": r"(?:i|\xc4\xb0|\xc4\xb1)",
    "k": r"(?:k|\xe2\x84\xaa)",
    "s": r"(?:s|\xc5\xbf)",
}


def pcre_escape(text: str) -> str:
    parts: list[str] = []
    for ch in text:
        folded = ASCII_UNICODE_FOLD.get(ch.lower())
        if folded is not None:
            parts.append(folded)
        elif ch.isalnum():
            parts.append(ch)
        else:
            parts.append(f"\\x{ord(ch):02x}")
    return "".join(parts)


def prefilter_candidates(
    root: Path, prefixes: list[str], spellings: list[tuple[str, str]]
) -> list[str] | None:
    if any(ord(ch) > 127 or ch in "\n\r\x00" for _, text in spellings for ch in text):
        return None
    wanted = normalize_prefixes(prefixes)
    env = {**os.environ, "LC_ALL": "C"}
    path_args = ["--", *wanted] if wanted else []
    pattern = (
        "(?i:"
        + "|".join(pcre_escape(text) for _, text in spellings)
        + r")|\x00|\xff\xfe|\xfe\xff"
    )
    p_ls = subprocess.Popen(  # noqa: S603
        [_GIT, "-C", str(root), "ls-files", "-v", "-s", "-z"],
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        env=env,
    )
    p_grep = subprocess.Popen(  # noqa: S603
        [
            _GIT,
            "-c",
            "color.ui=false",
            "-c",
            "color.grep=false",
            "-c",
            "grep.fullName=false",
            "-C",
            str(root),
            "grep",
            "--no-color",
            "-P",
            "-a",
            "-l",
            "-z",
            "-e",
            pattern,
            *path_args,
        ],
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        env=env,
    )
    g_out, _ = p_grep.communicate()
    ls_out, _ = p_ls.communicate()
    if p_ls.returncode != 0:
        raise UsageError(f"not a git work tree: {root}")
    if p_grep.returncode not in (0, 1):
        return None
    all_files: list[str] = []
    always_scan: set[str] = set()
    for rec in ls_out.split(b"\0"):
        if not rec:
            continue
        meta, name = rec.split(b"\t", 1)
        rel = name.decode("utf-8", "surrogateescape")
        if matches_prefixes(rel, wanted):
            all_files.append(rel)
            parts = meta.split(b" ", 2)
            tag = parts[0] if parts else b""
            mode = parts[1] if len(parts) > 1 else b""
            if mode == b"120000" or tag == b"S" or tag.islower():
                always_scan.add(rel)
    matched = {
        rel for rel in g_out.decode("utf-8", "surrogateescape").split("\0") if rel
    }
    needed = matched | always_scan
    return [rel for rel in all_files if rel in needed and (root / rel).is_file()]


def unreadable(data: bytes) -> str | None:
    """Why the bytes are not UTF-8-compatible text, or None when they are."""
    for bom, reason in WIDE_BOMS:
        if data.startswith(bom):
            return reason
    if b"\0" in data[:8192]:
        return "binary"
    return None


def decode(data: bytes) -> tuple[str, str]:
    """(bom, text) with every byte recoverable by encode()."""
    text = data.decode("utf-8", "surrogateescape")
    if text.startswith(BOM):
        return BOM, text[1:]
    return "", text


def encode(bom: str, text: str) -> bytes:
    return (bom + text).encode("utf-8", "surrogateescape")


def anchor(lines: list[str], i: int) -> str:
    """Hash of line i and its neighbors ("" past either end), each without a CR."""
    near = (
        lines[i - 1] if i else "",
        lines[i],
        lines[i + 1] if i + 1 < len(lines) else "",
    )
    raw = "\n".join(t.removesuffix("\r") for t in near)
    return hashlib.sha256(raw.encode("utf-8", "surrogateescape")).hexdigest()[:12]


def control_count(data: bytes) -> int:
    return sum(1 for b in data if b < 0x20 and b not in (9, 10, 13))


def read(root: Path, rel: str) -> bytes:
    try:
        return (root / rel).read_bytes()
    except OSError as exc:
        raise UsageError(f"cannot read {rel}: {exc.strerror}") from exc


CONTROL = re.compile(r"[\x00-\x08\x0a-\x1f\x7f]")
UNICODE_BREAKS = re.compile("[\u0085\u2028\u2029\u202a-\u202e\u2066-\u2069]")


def shown(line: str) -> str:
    """The line without its CR terminator, tab as \\t, other C0 and DEL as \\xNN,
    and Unicode line breaks and bidi controls as \\uXXXX."""
    text = CONTROL.sub(lambda m: f"\\x{ord(m[0]):02x}", line.removesuffix("\r"))
    text = UNICODE_BREAKS.sub(lambda m: f"\\u{ord(m[0]):04x}", text)
    return text.replace("\t", "\\t")


def _emit_find_output(
    fmt: str,
    rows: list[tuple[str, str, int, int, str, str, str, str]],
    skips: list[tuple[str, str]],
) -> None:
    if fmt == "summary":
        per_file = Counter(row[1] for row in rows)
        per_class = Counter(row[0] for row in rows)
        for rel, n in per_file.items():
            print(f"file\t{rel}\t{n}")
        for cls in CLASSES:
            print(f"class\t{cls}\t{per_class[cls]}")
        print(f"sites: {len(rows)}")
        print(f"skipped: {len(skips)}")
        return
    if fmt == "json":
        payload = [
            {"class": "skip", "path": rel, "reason": why} for rel, why in skips
        ] + [
            {
                "class": row[0],
                "path": row[1],
                "line": row[2],
                "col": row[3],
                "form": row[4],
                "reason": row[5],
                "anchor": row[6],
                "text": row[7],
            }
            for row in rows
        ]
        print(json.dumps(payload, indent=2))
        return
    for rel, why in skips:
        print(f"skip\t{rel}\t{why}")
    for row in rows:
        print("\t".join(str(c) for c in row))


def cmd_find(args: argparse.Namespace) -> int:
    root = Path(args.root)
    base = root.resolve()
    spellings = forms(args.old)
    compiled = compile_spellings(spellings)
    candidates: list[str] | None = None
    if not getattr(args, "no_prefilter", False):
        candidates = prefilter_candidates(root, args.paths, spellings)
    if candidates is None:
        candidates = tracked(root, args.paths)
    rows: list[tuple[str, str, int, int, str, str, str, str]] = []
    skips: list[tuple[str, str]] = []
    for rel in candidates:
        try:
            where = (root / rel).resolve()
        except (OSError, RuntimeError):
            skips.append((rel, "outside-root"))
            continue
        if not where.is_relative_to(base):
            skips.append((rel, "outside-root"))
            continue
        data = read(root, rel)
        why = unreadable(data)
        if why:
            skips.append((rel, why))
            continue
        _, text = decode(data)
        cls, reason = classify(where.relative_to(base).as_posix(), text)
        lines = text.split("\n")
        for num, line in enumerate(lines, 1):
            found = matches(line, spellings, compiled)
            if found:
                mark = anchor(lines, num - 1)
                rows += [
                    (cls, rel, num, start + 1, tag, reason, mark, shown(line))
                    for start, _, tag in found
                ]
    _emit_find_output(args.format, rows, skips)
    return 0 if rows else 1


def parse_site(site: str) -> tuple[str, int, int, str]:
    parts = site.rsplit(":", 3)
    if (
        len(parts) != 4
        or not parts[0]
        or not all(p.isdigit() and int(p) >= 1 for p in parts[1:3])
        or not ANCHOR.match(parts[3])
    ):
        raise UsageError(f"site must be path:line:col:anchor, got {site!r}")
    path = parts[0].replace("\\", "/").removeprefix("./")
    return path, int(parts[1]), int(parts[2]), parts[3]


def plan_file(
    root: Path, rel: str, sites: list[tuple[int, int, str]], args: argparse.Namespace
) -> tuple[list[str], bytes, bytes, list[str]]:
    data = read(root, rel)
    tags = [f"{rel}:{n}:{c}" for n, c, _ in sites]
    why = unreadable(data)
    if why:
        return [f"{t}: {why} file is not editable" for t in tags], data, data, []
    if (root / rel).stat().st_nlink > 1:
        return [f"{t}: a hardlink is not editable" for t in tags], data, data, []
    bom, text = decode(data)
    cls, reason = classify(rel, text)
    if cls in LOCKED or (cls == "fixture" and not args.allow_fixture):
        return (
            [f"{t}: class {cls} ({reason}) is not editable" for t in tags],
            data,
            data,
            [],
        )
    spellings = forms(args.old)
    lines = text.split("\n")
    refusals = []
    edits: dict[int, list[tuple[int, int, str, str]]] = {}
    for num, col, mark in sites:
        tag = f"{rel}:{num}:{col}"
        if num > len(lines):
            refusals.append(f"{tag}: line past the end of the file")
            continue
        line = lines[num - 1]
        if anchor(lines, num - 1) != mark:
            refusals.append(f"{tag}: line text changed since find (anchor {mark})")
            continue
        hit = [m for m in matches(line, spellings) if m[0] == col - 1]
        if not hit:
            refusals.append(f"{tag}: no match of the value at col {col}")
            continue
        start, end, form = hit[0]
        spelled = render(form, args.new)
        if spelled is None:
            refusals.append(f"{tag}: new value has no {form} spelling")
            continue
        edits.setdefault(num, []).append((start, end, form, spelled))
    rows = []
    for num, spans in sorted(edits.items()):
        line = lines[num - 1]
        for start, end, _, spelled in sorted(spans, reverse=True):
            line = line[:start] + spelled + line[end:]
        lines[num - 1] = line
        rows += [
            f"applied\t{rel}\t{num}\t{start + 1}\t{form}\t{shown(line)}"
            for start, _, form, _ in sorted(spans)
        ]
    new_data = encode(bom, "\n".join(lines))
    if not refusals and control_count(new_data) != control_count(data):
        refusals = [f"{t}: write would change the control-byte count" for t in tags]
    return refusals, data, new_data, rows


def _restore_file(path: Path, old: bytes) -> bool:
    try:
        path.write_bytes(old)
    except OSError:
        return False
    return True


def write_all(writes: list[tuple[Path, bytes, bytes]]) -> None:
    temps: list[Path] = []
    replaced: list[tuple[Path, bytes]] = []
    try:
        for path, old, new in writes:
            fd, tmp = tempfile.mkstemp(
                dir=path.parent, prefix=f".{path.name}.", suffix=".tmp"
            )
            tmp_path = Path(tmp)
            temps.append(tmp_path)
            with os.fdopen(fd, "wb") as handle:
                handle.write(new)
            tmp_path.chmod(stat.S_IMODE(path.stat().st_mode))
            tmp_path.replace(path)
            replaced.append((path, old))
    except OSError as exc:
        for tmp_path in temps:
            tmp_path.unlink(missing_ok=True)
        lost = [str(path) for path, old in replaced if not _restore_file(path, old)]
        if lost:
            raise UsageError(
                f"write failed ({exc}); NOT restored: {', '.join(lost)}"
            ) from exc
        raise UsageError(f"write failed, every file restored: {exc}") from exc


def _group_apply_sites(
    root: Path, base: Path, known: dict[Path, str], raw_sites: list[str]
) -> tuple[dict[str, list[tuple[int, int, str]]], list[str]]:
    refusals: list[str] = []
    by_file: dict[str, list[tuple[int, int, str]]] = {}
    for site in raw_sites:
        given, num, col, mark = parse_site(site)
        path = root / given
        where = f"{given}:{num}:{col}"
        if path.is_symlink():
            refusals.append(f"{where}: a symlink is not editable")
            continue
        try:
            resolved = path.resolve()
        except (OSError, RuntimeError):
            refusals.append(f"{where}: outside the root")
            continue
        rel = known.get(resolved)
        if not resolved.is_relative_to(base):
            refusals.append(f"{where}: outside the root")
        elif rel is None:
            refusals.append(f"{where}: not a tracked file")
        elif (num, col, mark) not in by_file.setdefault(rel, []):
            by_file[rel].append((num, col, mark))
    return by_file, refusals


def cmd_apply(args: argparse.Namespace) -> int:
    root = Path(args.root)
    base = root.resolve()
    known = {base / t: t for t in tracked(root, [])}
    by_file, refusals = _group_apply_sites(root, base, known, args.sites)
    writes: list[tuple[Path, bytes, bytes]] = []
    printed: list[str] = []
    for rel, sites in by_file.items():
        file_refusals, old, new, rows = plan_file(root, rel, sites, args)
        refusals += file_refusals
        if not file_refusals:
            writes.append((root / rel, old, new))
            printed += rows
    for path, _, _ in writes:
        if not os.access(path, os.W_OK):
            refusals.append(f"{path.relative_to(root)}: not writable")
    if refusals:
        for msg in refusals:
            print(f"refused: {msg}", file=sys.stderr)
        return 3
    write_all(writes)
    for row in printed:
        print(row)
    return 0


def main(argv: list[str] | None = None) -> int:
    for stream in (sys.stdout, sys.stderr):
        if isinstance(stream, io.TextIOWrapper):
            stream.reconfigure(
                encoding="utf-8", errors="backslashreplace", newline="\n"
            )
    parser = argparse.ArgumentParser(description=(__doc__ or "").split("\n")[0])
    sub = parser.add_subparsers(dest="cmd", required=True)
    find = sub.add_parser(
        "find", help="list every site that states the value (read-only)"
    )
    find.add_argument("--old", required=True)
    find.add_argument("--root", default=".")
    find.add_argument("--format", choices=("tsv", "summary", "json"), default="tsv")
    find.add_argument("--no-prefilter", action="store_true", help=argparse.SUPPRESS)
    find.add_argument("paths", nargs="*", metavar="PATH")
    apply = sub.add_parser(
        "apply", help="substitute the value on listed path:line:col:anchor sites"
    )
    apply.add_argument("--old", required=True)
    apply.add_argument("--new", required=True)
    apply.add_argument("--root", default=".")
    apply.add_argument("--allow-fixture", action="store_true")
    apply.add_argument("sites", nargs="+", metavar="SITE")
    sub.add_parser(
        "rules", help="print every classification rule, in the order applied"
    )
    args = parser.parse_args(argv)
    if args.cmd == "rules":
        for row in RULES:
            print("\t".join(row))
        return 0
    if not args.old:
        parser.error("--old must not be empty")
    try:
        return cmd_find(args) if args.cmd == "find" else cmd_apply(args)
    except UsageError as exc:
        print(f"value-sites: {exc}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main())
