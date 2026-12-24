#!/usr/bin/env python3
from __future__ import annotations

import argparse
import contextlib
import datetime as dt
import functools
import json
import os
import re
import stat
import sys
import tempfile
from collections.abc import Generator, Iterable, Sequence
from dataclasses import dataclass
from pathlib import Path
from typing import Any, TextIO

if str(_SCRIPTS_DIR := Path(__file__).resolve().parent) not in sys.path:
    sys.path.insert(0, str(_SCRIPTS_DIR))

if str(_LIB_DIR := Path(__file__).resolve().parents[3] / "lib") not in sys.path:
    sys.path.insert(0, str(_LIB_DIR))

import policy_cascade
from claude_projects import (
    PROJECT_NAME_CAP,
    ProjectSlugResolver,
    TranscriptReaderCwdAdapter,
)
from inventory_classifiers import (
    DAY,
    TMP_MIN_AGE_DAYS,
    VERSION_RE,
    Classification,
    ClaudeHarnessClassifier,
    DanglingSymlinkClassifier,
    DictClassifierAdapter,
    EntryClassifierPort,
    InMemoryLivenessAdapter,
    ProcLivenessAdapter,
    SupersededVersionClassifier,
    TmpProducerClassifier,
    UnavailableLivenessAdapter,
    VersionLivenessPort,
    VersionUse,
    WalkContext,
    _in_use,
    _liveness_from_running,
    _within,
    default_classifiers,
    running_paths,
)
from plugin_cache_versions import (
    INSTALLED_PLUGINS,
    ORPHAN_SWEEP_DAYS,
    FsGuardedTextReader,
    inspect_plugin_cache,
    load_registry,
    orphan_marker,
    resolve,
    resolve_claude_dir,
)

__all__ = [
    "DAY",
    "INSTALLED_PLUGINS",
    "ORPHAN_SWEEP_DAYS",
    "PROJECT_NAME_CAP",
    "VERSION_RE",
    "DanglingSymlinkClassifier",
    "DictClassifierAdapter",
    "FsGuardedTextReader",
    "InMemoryLivenessAdapter",
    "TranscriptReaderCwdAdapter",
    "VersionUse",
    "_in_use",
    "_within",
    "inspect_plugin_cache",
    "load_registry",
    "orphan_marker",
    "resolve",
    "running_paths",
]

try:
    import pwd
except ImportError:
    pwd = None

ROW_COLUMNS = (
    "name",
    "ext",
    "size",
    "mtime",
    "owner",
    "producer",
    "category",
    "disposition",
    "reason",
    "evidence",
)
DISPOSITIONS = ("KEEP", "CANDIDATE", "UNKNOWN")
TMP_PRODUCERS = (
    ("pytest-of-", "pytest", None),
    ("claude-", "claude-code", None),
    ("npm-", "npm", None),
    ("uv-", "uv", None),
    ("playwright", "playwright", None),
    ("codex-", "codex", None),
    ("cursor-", "cursor-agent", None),
    (
        "systemd-private-",
        "systemd",
        "private /tmp of a service unit; removing it breaks the running unit until it restarts",
    ),
    (
        ".X11-unix",
        "xorg",
        "socket directory of the running X server; clients cannot connect without it",
    ),
    ("ssh-", "ssh-agent", "socket directory of a running ssh-agent"),
)
LINK_PRODUCERS = (
    ("/mise/", "mise"),
    ("/.claude/", "claude-code"),
    ("/.npm/", "npm"),
    ("/uv/", "uv"),
)
_WORD_PATTERN = r"[\w.@/+-]+"
_NAMED_TOOL = re.compile(
    rf"(?:managed|owned) by (?:the )?({_WORD_PATTERN}(?: {_WORD_PATTERN}){{0,2}})"
)
_CATEGORY_PHRASE = re.compile(
    rf"(?:(?:tool|os|system|app|vendor)[- ]?(?:managed|owned)|{_NAMED_TOOL.pattern})"
)
FILE_ATTRIBUTE_REPARSE_POINT = 0x0400
UNCLASSIFIED = {
    "producer": "unknown",
    "category": "unclassified",
    "disposition": "UNKNOWN",
    "reason": "no category rule attributes this entry",
}
_UNCLASSIFIED_CLS = Classification(**UNCLASSIFIED)
_UNSET: Any = object()
STORE_ENTRY_BUDGET = 10_000
BOUNDED_ENTRY_BUDGET = 250_000


def _iso(epoch: float) -> str:
    return dt.datetime.fromtimestamp(epoch, dt.timezone.utc).isoformat(
        timespec="seconds"
    )


@functools.cache
def _owner(uid: int) -> str:
    if pwd is not None:
        try:
            return pwd.getpwuid(uid).pw_name
        except KeyError:
            pass
    return str(uid)


def _descends(st: os.stat_result) -> bool:
    return stat.S_ISDIR(st.st_mode) and not (
        getattr(st, "st_file_attributes", 0) & FILE_ATTRIBUTE_REPARSE_POINT
    )


def bounded_tree_size(
    path: Path,
    budget: int,
    mounts: frozenset[str] = frozenset(),
    root_dev: int | None = None,
    skip: frozenset[str] = frozenset(),
) -> tuple[int, int, str | None]:
    total, counted, incomplete = 0, 0, None
    stack = [path]
    while stack:
        current = stack.pop()
        try:
            with os.scandir(current) as entries:
                for entry in entries:
                    if entry.path in skip:
                        continue
                    if counted >= budget:
                        return total, counted, "entry-budget-spent"
                    counted += 1
                    try:
                        st = entry.stat(follow_symlinks=False)
                    except OSError:
                        incomplete = incomplete or "unreadable-entry"
                        continue
                    if _descends(st):
                        if entry.path in mounts or (
                            root_dev and st.st_dev and st.st_dev != root_dev
                        ):
                            incomplete = incomplete or "mount-not-entered"
                            continue
                        stack.append(Path(entry.path))
                    else:
                        total += st.st_size
        except OSError:
            incomplete = incomplete or "unreadable-directory"
    return total, counted, incomplete


_BoundedStore = tuple[dict[str, str], bool, list[str]]


def _bounded_store_globs(stores: Iterable[Any]) -> list[_BoundedStore]:
    compiled = []
    for item in stores:
        entry = policy_cascade.protection_glob_entry(item)
        if entry is not None:
            pattern = entry["glob"].replace("\\", "/")
            is_absolute = policy_cascade.protection_glob_is_absolute(pattern)
            compiled.append((entry, is_absolute, pattern.split("/")))
    return compiled


def bounded_store_match(
    path: Path, home: Path, stores: Iterable[_BoundedStore]
) -> dict[str, str] | None:
    absolute = path.as_posix().replace("\\", "/").split("/")
    relative: list[str] = []
    if path != home:
        with contextlib.suppress(ValueError):
            relative = path.relative_to(home).as_posix().split("/")
    for entry, is_absolute, globs in stores:
        parts = absolute if is_absolute else relative
        if len(parts) == len(globs) and all(
            map(policy_cascade.glob_matches, parts, globs)
        ):
            return entry
    return None


def make_row(
    path: Path,
    classification: Classification | None = None,
    *,
    mounts: frozenset[str] = frozenset(),
    **fields: Any,
) -> dict[str, Any]:
    if classification is None:
        classification = Classification(**fields)
    elif fields:
        raise TypeError("make_row() accepts either a Classification or keyword fields")
    st = os.lstat(path)
    size = (
        bounded_tree_size(path, sys.maxsize, mounts=mounts, root_dev=st.st_dev)[0]
        if _descends(st)
        else st.st_size
    )
    return _stat_row(path, st, size, classification)


def _stat_row(
    path: Path,
    st: os.stat_result,
    size: int,
    cls: Classification,
) -> dict[str, Any]:
    row: dict[str, Any] = {
        "name": str(path),
        "ext": "" if stat.S_ISDIR(st.st_mode) else path.suffix,
        "size": size,
        "mtime": _iso(st.st_mtime),
        "owner": _owner(st.st_uid),
        "producer": cls.producer,
        "category": cls.category,
        "disposition": cls.disposition,
        "reason": cls.reason,
    }
    if cls.evidence is not None:
        row["evidence"] = cls.evidence
    return row


def superseded_versions(
    parents: Iterable[Path],
    running: Iterable[str] | None = (),
    launcher_dirs: Iterable[Path] = (),
    *,
    liveness: VersionLivenessPort | None = None,
) -> list[dict[str, Any]]:
    live = _liveness_from_running(running, liveness)
    classifier = SupersededVersionClassifier(launcher_dirs=tuple(launcher_dirs))
    ctx = WalkContext(
        target=Path("/"),
        home=Path.home(),
        tmp_dir=tmp_root(),
        claude_dir=None,
        now=0.0,
        liveness=live,
    )
    classifier.prepare(ctx)
    rows: list[dict[str, Any]] = []
    for parent in parents:
        classified = classifier.classify_parent(parent, require_dotted=False)
        for path_str, cls in classified.items():
            rows.append(make_row(Path(path_str), cls))
    return rows


def plugin_cache_versions(claude_dir: Path, now: float) -> list[dict[str, Any]]:
    classifier = ClaudeHarnessClassifier()
    ctx = WalkContext(
        target=claude_dir / "plugins" / "cache",
        home=Path.home(),
        tmp_dir=tmp_root(),
        claude_dir=claude_dir,
        now=now,
        liveness=UnavailableLivenessAdapter(),
    )
    classified = classifier.classify_plugin_cache(claude_dir, ctx)
    return [
        make_row(Path(path_str), cls)
        for path_str, cls in classified.items()
        if cls.category == "plugin-cache-version"
    ]


def tmp_entries(
    tmp_dir: Path,
    now: float,
    running: Iterable[str] | None = (),
    min_age_days: float = TMP_MIN_AGE_DAYS,
    producers: tuple[tuple[str, str, str | None], ...] = TMP_PRODUCERS,
) -> list[dict[str, Any]]:
    live = _liveness_from_running(running)
    classifier = TmpProducerClassifier(min_age_days=min_age_days, producers=producers)
    ctx = WalkContext(
        target=tmp_dir,
        home=Path.home(),
        tmp_dir=tmp_dir,
        claude_dir=None,
        now=now,
        liveness=live,
    )
    classifier.prepare(ctx)
    rows: list[dict[str, Any]] = []
    try:
        entries = sorted(tmp_dir.resolve().iterdir())
    except OSError:
        return rows
    for path in entries:
        cls = classifier._by_path.get(str(path))
        if cls is not None:
            rows.append(make_row(path, cls))
    return rows


def decode_project(encoded: str, fs_root: Path = Path("/")) -> str | None:
    return ProjectSlugResolver(fs_root=fs_root).decode_slug(encoded)


def project_transcripts(
    projects_dir: Path, fs_root: Path = Path("/")
) -> list[dict[str, Any]]:
    classifier = ClaudeHarnessClassifier()
    ctx = WalkContext(
        target=projects_dir,
        home=Path.home(),
        tmp_dir=tmp_root(),
        claude_dir=None,
        now=0.0,
        liveness=UnavailableLivenessAdapter(),
        fs_root=fs_root,
    )
    classified = classifier.classify_projects(projects_dir, ctx)
    return [make_row(Path(path_str), cls) for path_str, cls in classified.items()]


def dangling_row(path: Path) -> dict[str, Any]:
    producer = next(
        (p for hint, p in LINK_PRODUCERS if hint in path.as_posix()), "unknown"
    )
    return make_row(
        path,
        Classification(
            producer=producer,
            category="dangling-symlink",
            disposition="CANDIDATE",
            reason=f"points to {path.readlink()}, which does not exist",
        ),
    )


def tmp_root() -> Path:
    return Path("/tmp" if os.name == "posix" else tempfile.gettempdir()).resolve()  # noqa: S108  # false-positive: the folder to report on, nothing is created in it


def _default_classifiers() -> tuple[EntryClassifierPort, ...]:
    return default_classifiers(
        tmp_producers=TMP_PRODUCERS,
        link_producers=LINK_PRODUCERS,
    )


@dataclass(frozen=True)
class InventoryOptions:
    deep: bool
    home: Path
    tmp_dir: Path
    now: float
    running: Iterable[str] | None = ()
    skip: frozenset[str] = frozenset()
    mounts: frozenset[str] = frozenset()
    claude_dir: Path | Any | None = _UNSET
    liveness: VersionLivenessPort | None = None
    classifiers: Sequence[EntryClassifierPort] | None = None
    fs_root: Path = Path("/")
    bounded_stores: Sequence[Any] = ()
    store_entry_budget: int = STORE_ENTRY_BUDGET
    bounded_entry_budget: int = BOUNDED_ENTRY_BUDGET


class _InventoryWalker:
    def __init__(self, target: Path, options: InventoryOptions) -> None:
        self.deep = options.deep
        self.home = options.home
        self.skip = options.skip
        self.mounts = options.mounts
        self.store_entry_budget = options.store_entry_budget
        self.remaining = options.bounded_entry_budget
        live = _liveness_from_running(options.running, options.liveness)
        claude_dir = options.claude_dir
        if claude_dir is _UNSET:
            resolved_claude: Path | None = resolve_claude_dir(home=options.home)
        elif claude_dir is None:
            resolved_claude = None
        else:
            resolved_claude = Path(claude_dir).expanduser()
        ctx = WalkContext(
            target=target,
            home=options.home,
            tmp_dir=options.tmp_dir,
            claude_dir=resolved_claude,
            now=options.now,
            liveness=live,
            fs_root=options.fs_root,
        )
        self.active_classifiers: list[EntryClassifierPort] = (
            list(options.classifiers)
            if options.classifiers is not None
            else list(_default_classifiers())
        )
        for clf in self.active_classifiers:
            clf.prepare(ctx)
        self.dir_classifications: dict[str, Classification] = {}
        self.target = Path(target).resolve()
        self.stores = [
            store
            for store in _bounded_store_globs(options.bounded_stores)
            if not any(
                bounded_store_match(scope, self.home, [store])
                for scope in (self.target, *self.target.parents)
            )
        ]
        self.root_st = os.lstat(self.target)

    def children(
        self, directory: Path
    ) -> list[tuple[Path, os.stat_result | None, str]]:
        with os.scandir(directory) as it:
            entries = sorted(it, key=lambda e: e.name, reverse=True)
        for clf in self.active_classifiers:
            for key, cls in clf.classify_directory(directory, entries).items():
                self.dir_classifications.setdefault(key, cls)
        found: list[tuple[Path, os.stat_result | None, str]] = []
        for entry in entries:
            if entry.path in self.skip:
                continue
            try:
                found.append((Path(entry.path), entry.stat(follow_symlinks=False), ""))
            except OSError as exc:
                found.append((Path(entry.path), None, f"{type(exc).__name__}: {exc}"))
        return found

    def classify(self, path: Path, st: os.stat_result) -> Classification | None:
        for clf in self.active_classifiers:
            hit = clf.classify_entry(path, st)
            if hit is not None:
                return hit
        return self.dir_classifications.get(str(path))

    def row(self, path: Path, st: os.stat_result, size: int) -> dict[str, Any]:
        cls = self.classify(path, st)
        return _stat_row(path, st, size, cls if cls is not None else _UNCLASSIFIED_CLS)

    @staticmethod
    def not_entered(path: Path, st: os.stat_result, why: str) -> dict[str, Any]:
        return _stat_row(
            path,
            st,
            0,
            Classification(
                producer="unknown",
                category="not-walked",
                disposition="UNKNOWN",
                reason=f"{why}; its contents and size are not counted",
            ),
        )

    def bounded(
        self, path: Path, st: os.stat_result, store: dict[str, str]
    ) -> dict[str, Any]:
        budget = max(0, min(self.store_entry_budget, self.remaining))
        size, counted, incomplete = bounded_tree_size(
            path,
            budget,
            mounts=self.mounts,
            root_dev=self.root_st.st_dev,
            skip=self.skip,
        )
        self.remaining -= counted
        reason = store.get("reason") or "known-large store"
        told = (
            f"the size is a lower bound ({incomplete})"
            if incomplete
            else "the size is complete"
        )
        cls = self.classify(path, st)
        if cls is None:
            cls = Classification(
                producer="unknown",
                category="bounded-store",
                disposition="UNKNOWN",
                reason=(
                    f"{reason}; summed without listing its entries "
                    f"({counted} read), so {told}"
                ),
            )
        result = _stat_row(path, st, size, cls)
        result["coverage"] = {
            "walk": "bounded-sum",
            "store_glob": store["glob"],
            "store_reason": reason,
            "entries_counted": counted,
            "entry_budget": budget,
            "size_is_lower_bound": incomplete is not None,
            "incomplete_reason": incomplete,
        }
        return result

    @staticmethod
    def unread(path: Path, error: str) -> dict[str, Any]:
        return {
            "name": str(path),
            "ext": path.suffix,
            "size": 0,
            "mtime": None,
            "owner": None,
            **UNCLASSIFIED,
            "category": "not-walked",
            "reason": f"cannot be read ({error})",
        }

    def mounted(self, path: Path, st: os.stat_result) -> bool:
        return _descends(st) and bool(
            str(path) in self.mounts or (st.st_dev and st.st_dev != self.root_st.st_dev)
        )

    def summed(
        self, top: Path, top_st: os.stat_result
    ) -> Generator[dict[str, Any], None, int | None]:
        size, pending = 0, [(top, top_st)]
        while pending:
            current, current_st = pending.pop()
            try:
                with os.scandir(current) as it:
                    entries = list(it)
            except OSError as exc:
                why = f"unreadable ({type(exc).__name__}: {exc})"
                yield self.not_entered(current, current_st, why)
                if current == top:
                    return None
                continue
            for entry in entries:
                if entry.path in self.skip:
                    continue
                try:
                    st = entry.stat(follow_symlinks=False)
                except OSError as exc:
                    yield self.unread(Path(entry.path), f"{type(exc).__name__}: {exc}")
                    continue
                if not _descends(st):
                    size += st.st_size
                    continue
                path = Path(entry.path)
                if self.mounted(path, st):
                    yield self.not_entered(
                        path, st, "another filesystem is mounted here"
                    )
                elif (
                    store := bounded_store_match(path, self.home, self.stores)
                ) is not None:
                    store_row = self.bounded(path, st, store)
                    size += store_row["size"]
                    yield store_row
                else:
                    pending.append((path, st))
        return size

    def _visit_entry(
        self,
        path: Path,
        st: os.stat_result | None,
        error: str,
        stack: list[
            tuple[
                Path,
                os.stat_result,
                list[tuple[Path, os.stat_result | None, str]],
                list[int],
            ]
        ],
        total: list[int],
    ) -> Iterable[dict[str, Any]]:
        if st is None:
            yield self.unread(path, error)
            return
        if self.mounted(path, st):
            yield self.not_entered(path, st, "another filesystem is mounted here")
            return
        descends = _descends(st)
        store = bounded_store_match(path, self.home, self.stores) if descends else None
        if store is not None:
            store_row = self.bounded(path, st, store)
            total[0] += store_row["size"]
            yield store_row
            return
        if self.deep and descends:
            try:
                stack.append((path, st, self.children(path), [0]))
            except OSError as exc:
                yield self.not_entered(
                    path, st, f"unreadable ({type(exc).__name__}: {exc})"
                )
            return
        size = (yield from self.summed(path, st)) if descends else st.st_size
        if size is not None:
            total[0] += size
            yield self.row(path, st, size)

    def walk(self) -> Iterable[dict[str, Any]]:
        try:
            stack = [(self.target, self.root_st, self.children(self.target), [0])]
        except OSError as exc:
            yield self.not_entered(
                self.target, self.root_st, f"unreadable ({type(exc).__name__}: {exc})"
            )
            return
        while stack:
            directory, dir_st, pending, total = stack[-1]
            if not pending:
                stack.pop()
                if stack:
                    stack[-1][3][0] += total[0]
                yield self.row(directory, dir_st, total[0])
                continue
            path, st, error = pending.pop()
            yield from self._visit_entry(path, st, error, stack, total)


def inventory_rows(
    target: Path,
    options: InventoryOptions,
) -> Iterable[dict[str, Any]]:
    yield from _InventoryWalker(target, options).walk()


def _category_only(reason: str) -> bool:
    parts = [
        p for p in re.split(r"\s*(?:[;,.]|\band\b)\s*", reason.strip().lower()) if p
    ]
    return not parts or all(_CATEGORY_PHRASE.fullmatch(p) for p in parts)


def _shows_reference(reason: str, evidence: object) -> bool:
    if not isinstance(evidence, dict):
        return False
    tool = str(evidence.get("tool") or "").strip().lower()
    return bool(
        tool
        and str(evidence.get("references") or "").strip()
        and any(
            tool in m.group(1).split() for m in _NAMED_TOOL.finditer(reason.lower())
        )
    )


def validate_report(rows: Iterable[dict[str, Any]]) -> list[str]:
    failures = []
    for index, row in enumerate(rows):
        label = str(row.get("name") or f"row {index}")
        missing = [c for c in ROW_COLUMNS if c != "evidence" and c not in row]
        if missing:
            failures.append(f"{label}: missing columns {', '.join(missing)}")
            continue
        if row["disposition"] not in DISPOSITIONS:
            failures.append(
                f"{label}: disposition {row['disposition']!r} is not one of {DISPOSITIONS}"
            )
            continue
        if row["disposition"] != "KEEP":
            continue
        reason = str(row["reason"] or "")
        if not reason.strip():
            failures.append(f"{label}: KEEP reason is empty")
        elif _category_only(reason) and not _shows_reference(
            reason, row.get("evidence")
        ):
            failures.append(
                f"{label}: KEEP reason {reason!r} is only a category phrase "
                "and no evidence shows the named tool still references the entry"
            )
    return failures


def _linux_mount_points(
    mountinfo: Path = Path("/proc/self/mountinfo"),
) -> frozenset[str]:
    try:
        text = mountinfo.read_text(encoding="utf-8", errors="surrogateescape")
    except OSError:
        return frozenset()
    found: set[str] = set()
    for line in text.splitlines():
        parts = line.split()
        if len(parts) < 5:
            continue
        point = re.sub(r"\\([0-7]{3})", lambda m: chr(int(m.group(1), 8)), parts[4])
        found.add(point)
    return frozenset(found)


def _write_rows(
    handle: TextIO,
    rows: Iterable[dict[str, Any]],
    validate: bool,
    failures: list[str],
) -> None:
    for row in rows:
        handle.write(json.dumps(row, sort_keys=True) + "\n")
        if validate:
            failures.extend(validate_report([row]))


def _stream_rows(
    stream_rows: Iterable[dict[str, Any]],
    out_path: Path | None,
    validate: bool,
) -> tuple[int, list[str]]:
    failures: list[str] = []
    if out_path is not None:
        try:
            with out_path.open("w", encoding="utf-8") as fh:
                _write_rows(fh, stream_rows, validate, failures)
        except OSError as exc:
            print(f"error: cannot write --out {out_path}: {exc}", file=sys.stderr)
            return 2, failures
        return 0, failures
    try:
        _write_rows(sys.stdout, stream_rows, validate, failures)
    except BrokenPipeError:
        return 0, failures
    return 0, failures


def main(argv: Sequence[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        prog="deep_inventory.py",
        description="Read-only deep disk inventory streaming validated JSONL rows.",
    )
    parser.add_argument("target", help="Directory to inventory.")
    depth = parser.add_mutually_exclusive_group()
    depth.add_argument(
        "--deep",
        action="store_true",
        help="Walk every nested directory (default when TARGET is $HOME).",
    )
    depth.add_argument(
        "--shallow",
        action="store_true",
        help="Emit only immediate children (and TARGET itself).",
    )
    parser.add_argument(
        "--out",
        default=None,
        help="Write JSONL rows to PATH instead of stdout.",
    )
    parser.add_argument(
        "--claude-dir",
        default=None,
        help="Claude config directory (default: $CLAUDE_CONFIG_DIR or ~/.claude).",
    )
    parser.add_argument(
        "--no-claude",
        action="store_true",
        help="Disable Claude harness classifiers.",
    )
    parser.add_argument(
        "--no-validate",
        action="store_true",
        help="Skip KEEP-reason validation.",
    )
    args = parser.parse_args(list(argv) if argv is not None else None)

    target_input = Path(args.target).expanduser()
    if not target_input.is_dir():
        print(
            f"error: target is not an existing directory: {args.target}",
            file=sys.stderr,
        )
        return 2
    target = target_input.resolve()
    home = Path.home().resolve()
    deep = True if args.deep else (False if args.shallow else target == home)

    claude_dir: Path | None
    if args.no_claude:
        claude_dir = None
    elif args.claude_dir:
        claude_dir = Path(args.claude_dir).expanduser()
    else:
        claude_dir = resolve_claude_dir(home=home)

    out_path = Path(args.out).expanduser().resolve() if args.out else None
    skip = frozenset({str(out_path)}) if out_path is not None else frozenset()
    stream_rows = inventory_rows(
        target,
        InventoryOptions(
            deep=deep,
            home=home,
            tmp_dir=tmp_root(),
            now=dt.datetime.now(dt.timezone.utc).timestamp(),
            liveness=ProcLivenessAdapter(),
            skip=skip,
            mounts=_linux_mount_points(),
            claude_dir=claude_dir,
        ),
    )
    rc, failures = _stream_rows(stream_rows, out_path, not args.no_validate)
    if rc != 0:
        return rc
    if failures:
        for msg in failures:
            print(f"validation error: {msg}", file=sys.stderr)
        return 3
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
