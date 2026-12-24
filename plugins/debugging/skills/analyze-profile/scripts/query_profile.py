#!/usr/bin/env python3
import argparse
import collections
import contextlib
import math
import sqlite3
import sys
from pathlib import Path

ALLOWED_ACTIONS = {
    sqlite3.SQLITE_SELECT,
    sqlite3.SQLITE_READ,
    sqlite3.SQLITE_FUNCTION,
    sqlite3.SQLITE_RECURSIVE,
}
INT64 = range(-(2**63), 2**63)


def read_only(action, *_):
    return sqlite3.SQLITE_OK if action in ALLOWED_ACTIONS else sqlite3.SQLITE_DENY


def connect_read_only(path):
    con = sqlite3.connect(f"{path.resolve().as_uri()}?mode=ro", uri=True)
    con.set_authorizer(read_only)
    return con


def number_or_text(value):
    try:
        number = int(value)
    except ValueError:
        try:
            decimal = float(value)
        except ValueError:
            return value
        return decimal if math.isfinite(decimal) else value
    if number not in INT64:
        raise ValueError(f"{value} does not fit in a 64-bit integer")
    return number


class RefusedError(Exception):
    def __init__(self, message, code=2):
        super().__init__(message)
        self.code = code


class OneLineParser(argparse.ArgumentParser):
    def error(self, message):
        raise RefusedError(f"{self.prog}: {message}")


@contextlib.contextmanager
def open_heap(path):
    if not path.is_file():
        raise RefusedError(f"database not found: {path}")
    try:
        with contextlib.closing(connect_read_only(path)) as con:
            row = con.execute(
                "SELECT value FROM meta WHERE key = ?", ("format",)
            ).fetchone()
            if row is None or row[0] != "heapsnapshot":
                raise RefusedError(f"{path} is not a heapsnapshot database")
            yield con
    except sqlite3.Error as exc:
        raise RefusedError(f"{path}: {exc}") from exc


def type_counts(con):
    rows = con.execute(
        "SELECT type, name, COUNT(*), SUM(self_size) FROM nodes GROUP BY type, name"
    )
    return {(kind, name): (count, size or 0) for kind, name, count, size in rows}


def compare(argv):
    parser = OneLineParser(prog="query_profile.py compare")
    parser.add_argument("before", type=Path)
    parser.add_argument("after", type=Path)
    parser.add_argument("--limit", type=int, default=20)
    args = parser.parse_args(argv)
    if args.limit < 0:
        raise RefusedError("--limit must not be negative")
    counts = []
    for path in (args.before, args.after):
        with open_heap(path) as con:
            counts.append(type_counts(con))
    before, after = counts
    rows = []
    for kind, name in before.keys() | after.keys():
        n0, b0 = before.get((kind, name), (0, 0))
        n1, b1 = after.get((kind, name), (0, 0))
        rows.append((kind, name, n0, n1, n1 - n0, b0, b1, b1 - b0))
    rows.sort(key=lambda r: (-r[7], -r[4], str(r[0]), str(r[1])))
    return [
        "type\tname\tbefore_n\tafter_n\tdelta_n\tbefore_bytes\tafter_bytes\tdelta_bytes",
        *("\t".join(map(str, row)) for row in rows[: args.limit]),
    ]


def retainers(argv):
    parser = OneLineParser(prog="query_profile.py retainers")
    parser.add_argument("db", type=Path)
    parser.add_argument("idx", type=int)
    args = parser.parse_args(argv)
    with open_heap(args.db) as con:
        node = "SELECT idx, node_id, type, name FROM nodes WHERE idx = ?"
        if con.execute(node, (args.idx,)).fetchone() is None:
            raise RefusedError(f"no node with idx {args.idx} in {args.db}")
        holders = (
            "SELECT from_idx, type, name FROM edges "
            "WHERE to_idx = ? AND type != 'weak' ORDER BY seq"
        )
        reached = {args.idx: (None, "")}
        queue = collections.deque([args.idx])
        while queue and 0 not in reached:
            current = queue.popleft()
            for holder, kind, name in con.execute(holders, (current,)):
                if holder not in reached:
                    reached[holder] = (current, f"{kind}:{name}")
                    queue.append(holder)
                    if holder == 0:
                        break
        if 0 not in reached:
            raise RefusedError(f"no path from the root reaches idx {args.idx}", 1)
        chain = []
        step = 0
        while step is not None:
            chain.append(step)
            step = reached[step][0]
        lines = ["depth\tidx\tnode_id\ttype\tname\tvia"]
        for depth, idx in enumerate(reversed(chain)):
            info = con.execute(node, (idx,)).fetchone()
            lines.append("\t".join(map(str, (depth, *info, reached[idx][1]))))
    return lines


SUBCOMMANDS = {"compare": compare, "retainers": retainers}


def main(argv=None):
    argv = sys.argv[1:] if argv is None else list(argv)
    try:
        if argv and argv[0] in SUBCOMMANDS:
            print(*SUBCOMMANDS[argv[0]](argv[1:]), sep="\n")
            return 0
        return run_sql(argv)
    except RefusedError as exc:
        print(f"query_profile: {exc}", file=sys.stderr)
        return exc.code


def run_sql(argv):
    parser = argparse.ArgumentParser(description="Query a converted profile read-only.")
    parser.add_argument("db", type=Path)
    parser.add_argument("sql")
    parser.add_argument("--param", action="append", default=[], metavar="NAME=VALUE")
    args = parser.parse_args(argv)
    if not args.db.is_file():
        raise RefusedError(f"database not found: {args.db}")
    params = {}
    for item in args.param:
        name, sep, value = item.partition("=")
        if not sep or not name:
            raise RefusedError(f"--param needs NAME=VALUE, got {item!r}")
        try:
            params[name] = number_or_text(value)
        except ValueError as exc:
            raise RefusedError(f"--param {name}: {exc}") from exc
    try:
        con = connect_read_only(args.db)
        try:
            cursor = con.execute(args.sql, params)
            print(*(col[0] for col in cursor.description or ()), sep="\t")
            for row in cursor:
                print(*row, sep="\t")
        finally:
            con.close()
    except sqlite3.Error as exc:
        raise RefusedError(str(exc)) from exc
    return 0


if __name__ == "__main__":
    sys.exit(main())
