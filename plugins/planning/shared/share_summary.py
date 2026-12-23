"""Log parsing, telemetry summarization, and CLI parser construction for share.py."""

from __future__ import annotations

import argparse
import collections
import contextlib
import datetime
import json
import math
import re
import sys
from collections.abc import Callable, Mapping, Sequence
from pathlib import Path
from typing import Any, NoReturn, cast

LOG = "server.log"
LOG_TAIL = 200
FIELD = re.compile(r' (\w+)=(?:"([^"]*)"|(\S*))')
ESCAPE = re.compile(r"\\x([0-9a-f]{2})|\\u([0-9a-f]{4})")
LAT_EDGES = (100, 200, 300, 500, 750, 1000, 1500, 2000, 3000, 5000, 10000)
SLOW_GAP = 10000
TOP = 10


def _digits(value: str) -> bool:
    """Whether value is ASCII digits only: str.isdigit also takes '²', which int() refuses."""
    return value.isascii() and value.isdigit()


def is_error(line: str) -> bool:
    """A request entry with a 4xx or 5xx status, or a client entry, a fault."""
    parts = line.split(" ", 7)
    if len(parts) > 3 and parts[3] == "client":
        return True
    return (
        len(parts) > 6
        and parts[3] == "request"
        and parts[6][:8] in {"status=4", "status=5"}
    )


def logged_at(line: str) -> datetime.datetime | None:
    try:
        return datetime.datetime.strptime(line[:19], "%Y-%m-%d %H:%M:%S").astimezone()
    except ValueError:
        return None


def log_lines(directory: Path) -> list[str]:
    """Every line of server.log and its rotated files, oldest first."""
    rotated = sorted(
        (f for f in directory.glob(LOG + ".*") if _digits(f.suffix[1:])),
        key=lambda f: int(f.suffix[1:]),
        reverse=True,
    )
    lines: list[str] = []
    for f in [*rotated, directory / LOG]:
        with contextlib.suppress(OSError):
            lines += [
                line
                for line in f.read_text(encoding="utf-8", errors="replace").split("\n")
                if line
            ]
    return lines


def cmd_logs(directory: Path, a: Any) -> dict[str, Any] | str:
    """The newest LOG_TAIL lines of server.log and its rotated files, oldest first, or with --summary what they add up
    to (summarize); it needs no running server."""
    lines = log_lines(directory)
    if a.since is not None:
        cut = datetime.datetime.now().astimezone() - datetime.timedelta(minutes=a.since)
        lines = [line for line in lines if (logged_at(line) or cut) >= cut]
    if a.summary:
        out = summarize(lines)
        return {"ok": True, **out} if a.json else summary_text(out)
    if a.errors:
        lines = [line for line in lines if is_error(line)]
    return {"ok": True, "lines": lines[-LOG_TAIL:]}


def _unescape(value: str) -> str:
    return ESCAPE.sub(lambda m: chr(int(m[1] or m[2], 16)), value)


def entry_of(line: str) -> tuple[str | None, dict[str, str]]:
    parts = line.split(" ", 4)
    if len(parts) < 4:
        return None, {}
    return parts[3], {
        m[1]: _unescape(m[2] if m[2] is not None else m[3])
        for m in FIELD.finditer(" " + (parts[4] if len(parts) > 4 else ""))
    }


def tokens(message: str) -> dict[str, str]:
    result: dict[str, str] = {}
    for token in message.split(" "):
        if "=" in token:
            k, v = token.split("=", 1)
            result[k] = v
    return result


def rank(values: Sequence[float | int], q: float) -> float | int | None:
    ordered = sorted(values)
    return ordered[max(0, math.ceil(q * len(ordered)) - 1)] if ordered else None


def bucket_rank(counts: Sequence[int], q: float) -> int | None:
    need, seen = math.ceil(q * sum(counts)), 0
    for edge, n in zip((*LAT_EDGES, None), counts, strict=False):
        seen += n
        if seen >= need:
            return edge
    return None


def device(ua: str | None) -> str:
    """The device class of a page's `ua` ('<browser> <device>', web/core.js ua())."""
    return (ua or "").split(" ")[-1] or "unknown"


def browser(ua: str | None) -> str:
    words = (ua or "").split(" ")
    return words[0] if len(words) > 1 and words[0] else "unknown"


def _empty_lat_buckets() -> list[int]:
    return [0] * (len(LAT_EDGES) + 1)


def _empty_taps() -> dict[str, collections.Counter[str]]:
    return {k: collections.Counter() for k in ("use", "rage", "dead")}


class _SummaryState:
    def __init__(self) -> None:
        self.faults: dict[str, dict[str, Any]] = {}
        self.refusals: collections.Counter[tuple[str | None, str]] = (
            collections.Counter()
        )
        self.server_ms: collections.defaultdict[str | None, list[float]] = (
            collections.defaultdict(list)
        )
        self.repeats: collections.Counter[str] = collections.Counter()
        self.repeat_at: dict[str, str] = {}
        self.lat: collections.defaultdict[str, list[int]] = collections.defaultdict(
            _empty_lat_buckets
        )
        self.rollbacks: collections.Counter[str] = collections.Counter()
        self.gaps: list[tuple[int, str]] = []
        self.vitals: dict[str, dict[str, Any]] = {}
        self.sm: dict[str, int] = {
            "count": 0,
            "batches": 0,
            "pages": 0,
            "ownerPages": 0,
            "dropped": 0,
        }
        self.pages: set[str] = set()
        self.taps: dict[str, collections.Counter[str]] = _empty_taps()


def _count_key(state: _SummaryState, key: str, n: int, at: str) -> None:
    kind, _, name = key.partition(":")
    if kind == "rep" and name:
        state.repeats[name] += n
        state.repeat_at[name] = max(state.repeat_at.get(name, ""), at)
    elif kind in state.taps and name:
        state.taps[kind][name] += n


def _fold_summary(state: _SummaryState, message: str, ua: str, at: str) -> None:
    t = tokens(message)
    state.sm["count"] += 1
    pv = t.get("pv") or f"summary{state.sm['count']}"
    state.pages.add(pv)
    for k, v in t.items():
        if k.startswith("rep:") and _digits(v):
            _count_key(state, k, int(v), at)
    if t.get("owner") == "1":
        state.sm["ownerPages"] += int(pv not in state.vitals)
        state.vitals.setdefault(pv, {"owner": True})
        return
    v_rec = state.vitals.setdefault(pv, {"device": device(ua)})
    for k, val in t.items():
        if k.startswith("lat:"):
            for i, n in enumerate(val.split(",")[: len(LAT_EDGES) + 1]):
                state.lat[k[4:]][i] += int(n) if _digits(n) else 0
        elif k.startswith("rb:") and _digits(val):
            state.rollbacks[k[3:]] += int(val)
        elif k == "gap":
            state.gaps.extend(
                (int(g), str(v_rec["device"])) for g in val.split(",") if _digits(g)
            )
        elif k in ("inp", "lcp", "vitals"):
            v_rec[k] = val


def _fold_summary_batch(
    state: _SummaryState, line: str, fields: Mapping[str, str]
) -> None:
    try:
        items = json.loads(line.split(" data=", 1)[1])
    except (IndexError, ValueError):
        return
    state.sm["batches"] += 1
    dropped = fields.get("dropped", "")
    state.sm["dropped"] += int(dropped) if _digits(dropped) else 0
    with contextlib.suppress(ValueError):
        counts = json.loads(fields.get("counts") or "{}")
        if isinstance(counts, dict):
            for k, n in cast(dict[str, object], counts).items():
                if type(n) is int and n > 0:
                    _count_key(state, k, n, line[:19])
    if isinstance(items, list):
        for item in cast(list[object], items):
            if (
                isinstance(item, list)
                and len(cast(list[object], item)) == 2
                and all(isinstance(x, str) for x in cast(list[object], item))
            ):
                pair = cast(list[str], item)
                _fold_summary(state, pair[0], pair[1], line[:19])


def _fold_client_fault(
    state: _SummaryState, line: str, fields: Mapping[str, str]
) -> None:
    kind = fields.get("kind", "")
    if kind not in ("error", "rejection", "api", "layout"):
        return
    if kind == "layout" and not fields.get("message", "").startswith("anomaly="):
        return
    fp = fields.get("fp") or "|".join(
        (
            kind,
            fields.get("message", ""),
            fields.get("source", ""),
            fields.get("route", "") if kind == "api" else "",
        )
    )
    g = state.faults.setdefault(
        fp,
        {
            "fp": fields.get("fp", ""),
            "kind": kind,
            "message": fields.get("message", ""),
            "source": fields.get("source", ""),
            "route": fields.get("route", ""),
            "code": fields.get("code", ""),
            "count": 0,
            "firstSeen": line[:19],
            "lastSeen": line[:19],
            "devices": collections.Counter(),
            "browsers": collections.Counter(),
        },
    )
    g["count"] += 1
    g["firstSeen"] = min(g["firstSeen"], line[:19])
    g["lastSeen"] = max(g["lastSeen"], line[:19])
    g["devices"][device(fields.get("ua"))] += 1
    g["browsers"][browser(fields.get("ua"))] += 1


def _fold_line(state: _SummaryState, line: str) -> None:
    kind, f = entry_of(line)
    if kind == "request":
        status = int(f.get("status", "0") or 0)
        if 400 <= status < 500 and f.get("code"):
            state.refusals[(f.get("route"), f["code"])] += 1
        if (
            f.get("method") == "POST"
            and f.get("pid") not in (None, "host")
            and status < 500
        ):
            state.server_ms[f.get("route")].append(float(f.get("ms") or 0))
    elif kind == "summary-batch":
        _fold_summary_batch(state, line, f)
    elif kind == "client":
        _fold_client_fault(state, line, f)


def _summarize_vital(timed: Sequence[Mapping[str, Any]], name: str) -> dict[str, Any]:
    vals = [
        (int(str(v[name]).split(":")[0]), str(v["device"]))
        for v in timed
        if _digits(str(v.get(name, "")).split(":")[0])
    ]
    by = {
        dev: rank([x for x, d in vals if d == dev], 0.75)
        for dev in sorted({d for _, d in vals})
    }
    return {
        "p75Ms": rank([x for x, _ in vals], 0.75),
        "pages": len(vals),
        "byDevice": by,
        "missing": sum(
            1 for v in timed if v.get(name) == "missing" or v.get("vitals") == "missing"
        ),
    }


def summarize(lines: Sequence[str]) -> dict[str, Any]:
    """Counts from server.log lines: error fingerprints, refusals, network failures, latency,
    rollbacks, reconnect gaps, layout anomalies, INP/LCP, feature use, and summaries."""
    state = _SummaryState()
    for line in lines:
        _fold_line(state, line)
    for g in state.faults.values():
        if g["fp"]:
            g["count"] += state.repeats.pop(g["fp"], 0)
            g["lastSeen"] = max(g["lastSeen"], state.repeat_at.get(g["fp"], ""))
        g["devices"], g["browsers"] = dict(g["devices"]), dict(g["browsers"])

    def group(kinds: tuple[str, ...]) -> list[dict[str, Any]]:
        return sorted(
            (g for g in state.faults.values() if g["kind"] in kinds),
            key=lambda g: -int(g["count"]),
        )

    routes: dict[str, dict[str, Any]] = {}
    for route, counts in sorted(state.lat.items()):
        n = sum(counts)
        ms = state.server_ms.get(route, [])
        routes[route] = {
            "actions": n,
            "p50Ms": bucket_rank(counts, 0.5),
            "p95Ms": bucket_rank(counts, 0.95),
            "rollbacks": state.rollbacks[route],
            "rollbackRate": round(state.rollbacks[route] / n, 4) if n else None,
            "serverP50Ms": rank(ms, 0.5),
            "serverP95Ms": rank(ms, 0.95),
        }
    acts = sum(int(r["actions"]) for r in routes.values())
    timed = [v for v in state.vitals.values() if not v.get("owner")]
    anomalies: collections.Counter[tuple[str, str, str]] = collections.Counter()
    for g in group(("layout",)):
        t = tokens(g["message"])
        for dev, n in g["devices"].items():
            anomalies[(t.get("anomaly", ""), t.get("at", ""), dev)] += n
        if g["count"] > sum(g["devices"].values()):
            anomalies[
                (t.get("anomaly", ""), t.get("at", ""), next(iter(g["devices"])))
            ] += g["count"] - sum(g["devices"].values())
    return {
        "errors": [
            {
                k: g[k]
                for k in (
                    "fp",
                    "kind",
                    "message",
                    "source",
                    "count",
                    "firstSeen",
                    "lastSeen",
                    "devices",
                    "browsers",
                )
            }
            for g in group(("error", "rejection"))
        ][:TOP],
        "refusals": [
            {"route": r, "code": c, "count": n}
            for (r, c), n in state.refusals.most_common()
        ],
        "network": [
            {"route": g["route"], "code": g["code"], "count": g["count"]}
            for g in group(("api",))
        ],
        "latency": routes,
        "rollbacks": {
            "count": sum(state.rollbacks.values()),
            "actions": acts,
            "rate": round(sum(state.rollbacks.values()) / acts, 4) if acts else None,
        },
        "reconnect": {
            "count": len(state.gaps),
            "over10s": sum(1 for g, _ in state.gaps if g > SLOW_GAP),
            "worstMs": max((g for g, _ in state.gaps), default=None),
            "byDevice": dict(collections.Counter(d for _, d in state.gaps)),
        },
        "layout": [
            {"anomaly": a, "at": at, "device": dev, "count": n}
            for (a, at, dev), n in anomalies.most_common()
        ],
        "inp": _summarize_vital(timed, "inp"),
        "lcp": _summarize_vital(timed, "lcp"),
        "features": {
            k: [
                {"component": c, "count": n}
                for c, n in sorted(v.items(), key=lambda x: (-x[1], x[0]))
            ]
            for k, v in state.taps.items()
        },
        "summaries": {**state.sm, "pages": len(state.pages)},
        "repeatsUnmatched": sum(state.repeats.values()),
    }


def _fmt_ms(v: object) -> str:
    return "over 10 s" if v is None else f"{v} ms"


def _fmt_pct(r: float | None) -> str:
    return "-" if r is None else f"{r * 100:.1f}%"


def _fmt_devs(d: Mapping[str, Any]) -> str:
    return ", ".join(f"{k} {n}" for k, n in sorted(d.items()))


def _sec(title: str, lines: list[str]) -> dict[str, Any]:
    return {"title": title, "lines": lines or ["none"]}


def summary_sections(s: Mapping[str, Any]) -> list[dict[str, Any]]:
    """summarize's counts as sections for a person to read: [{title, lines}]."""
    sm, rb, rc = s["summaries"], s["rollbacks"], s["reconnect"]
    out = [
        _sec(
            "",
            [
                f"Summaries: {sm['count']} in {sm['batches']} batches from {sm['pages']} page views ({sm['ownerPages']} of them the owner's, left out of the timings)."
                + (
                    f" {sm['dropped']} more did not fit in their batch."
                    if sm["dropped"]
                    else ""
                )
            ],
        ),
        _sec(
            "Top errors:",
            [
                f"{g['count']}x {g['kind']}: {g['message'][:120]} {g['source']} ({_fmt_devs(g['devices'])}; {_fmt_devs(g['browsers'])}), first {g['firstSeen']}, last {g['lastSeen']}"
                for g in s["errors"]
            ],
        ),
        _sec(
            "Refusals by route and code (the server's own entries):",
            [f"{r['route']} {r['code']}: {r['count']}" for r in s["refusals"]],
        ),
        _sec(
            "Network failures and unanswered actions:",
            [f"{r['route']} {r['code']}: {r['count']}" for r in s["network"]],
        ),
        _sec(
            "Action latency, tap to answer (p50 and p95 as the upper edge of their bucket), with the server's own time:",
            [
                f"{route}: {r['actions']} actions, p50 up to {_fmt_ms(r['p50Ms'])}, p95 up to {_fmt_ms(r['p95Ms'])}; server p50 {r['serverP50Ms']} ms, p95 {r['serverP95Ms']} ms; "
                f"rollbacks {r['rollbacks']} ({_fmt_pct(r['rollbackRate'])})"
                for route, r in s["latency"].items()
            ],
        ),
    ]
    out[-1]["lines"].append(
        f"Rollback rate: {rb['count']} of {rb['actions']} actions ({_fmt_pct(rb['rate'])})"
    )
    out += [
        _sec(
            "",
            [
                f"Reconnect gaps after the page shows again: {rc['count']}, {rc['over10s']} over 10 s, worst {'-' if rc['worstMs'] is None else _fmt_ms(rc['worstMs'])} ({_fmt_devs(rc['byDevice'])})"
            ],
        ),
        _sec(
            "Layout anomalies by device:",
            [
                f"{a['anomaly']} at {a['at']}, {a['device']}: {a['count']}"
                for a in s["layout"]
            ],
        ),
        _sec(
            "",
            [
                f"{name.upper()} p75: {'-' if s[name]['p75Ms'] is None else str(s[name]['p75Ms']) + ' ms'} over {s[name]['pages']} page views ({_fmt_devs(s[name]['byDevice'])}); API missing on {s[name]['missing']}"
                for name in ("inp", "lcp")
            ],
        ),
    ]
    for k, title in (
        ("use", "Feature use, taps by component:"),
        ("rage", "Rage taps (three quick taps on one control) by component:"),
        ("dead", "Dead taps (a tap that changed nothing on the page) by component:"),
    ):
        out.append(
            _sec(title, [f"{x['component']}: {x['count']}" for x in s["features"][k]])
        )
    if s["repeatsUnmatched"]:
        out.append(
            _sec(
                "",
                [
                    f"Repeats whose first entry is no longer in the log: {s['repeatsUnmatched']}"
                ],
            )
        )
    return out


def summary_text(s: Mapping[str, Any]) -> str:
    return "\n\n".join(
        "\n".join(
            [x["title"], *(f"  {line}" for line in x["lines"])]
            if x["title"]
            else x["lines"]
        )
        for x in summary_sections(s)
    )


class Parser(argparse.ArgumentParser):
    def error(self, message: str) -> NoReturn:
        self.print_usage(sys.stderr)
        self.exit(1, f"{self.prog}: error: {message}\n")


def build_parser(doc: str | None, handlers: Mapping[str, Callable[..., Any]]) -> Parser:
    p = Parser(description=doc, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--dir", help="the session's data dir (every command but list)")
    sub = p.add_subparsers(dest="cmd", required=True)
    s = sub.add_parser("ensure-running")
    s.add_argument(
        "--open",
        action="store_true",
        help="open the owner's link in the default browser",
    )
    s.add_argument(
        "--defaults-file", help='settings for a new session: {"settings": {...}}'
    )
    s.add_argument(
        "--guest-port",
        type=int,
        help="the guest listener's port, chosen when the session is created",
    )
    s.add_argument(
        "--adopt-tunnel",
        nargs=2,
        metavar=("PID", "URL"),
        help="record a running cloudflared to the guest port as the tunnel",
    )
    s.add_argument(
        "--tunnel-hostname",
        help="run the named tunnel at this hostname (the tunnel_hostname option); empty: a quick tunnel; left out: the recorded tunnel's kind",
    )
    s.add_argument(
        "--tunnel-token-file",
        help="the named tunnel's token file, an absolute path or one starting with ~/ (the tunnel_token_file option); cloudflared runs from it, and with"
        " --tunnel-api-token-file share.py reads its account and tunnel ids",
    )
    s.add_argument(
        "--tunnel-api-token-file",
        help="a Cloudflare API token file, an absolute path or one starting with ~/ (the tunnel_api_token_file option): checks the tunnel's connectors and sets its route to this session's guest port",
    )
    s.set_defaults(fn=handlers["ensure-running"])
    s = sub.add_parser("stop")
    s.add_argument(
        "--keep-tunnel", action="store_true", help="keep the tunnel and the guest link"
    )
    s.set_defaults(fn=handlers["stop"])
    s = sub.add_parser("live-stop")
    s.add_argument("id", help="the live prototype, like L1")
    s.set_defaults(fn=handlers["live-stop"])
    sub.add_parser("restart").set_defaults(fn=handlers["restart"])
    sub.add_parser("status").set_defaults(fn=handlers["status"])
    s = sub.add_parser("url")
    s.add_argument(
        "--owner", action="store_true", help="print the owner's link (a credential)"
    )
    s.set_defaults(fn=handlers["url"])
    s = sub.add_parser("list")
    s.add_argument("--root", required=True, help="the memory dir to search")
    s.set_defaults(fn=handlers["list"])
    s = sub.add_parser("apply")
    s.add_argument("--file", required=True, help="ops JSON; deleted once it applies")
    s.set_defaults(fn=handlers["apply"])
    s = sub.add_parser("lease")
    s.add_argument("--release", action="store_true")
    s.set_defaults(fn=handlers["lease"])
    s = sub.add_parser("logs")
    s.add_argument(
        "--errors",
        action="store_true",
        help="only refusals (4xx), server errors (5xx) and the pages' error reports",
    )
    s.add_argument(
        "--since", type=float, metavar="MINUTES", help="only the last MINUTES minutes"
    )
    s.add_argument(
        "--summary",
        action="store_true",
        help="what the pages' telemetry adds up to, as plain text",
    )
    s.add_argument(
        "--json",
        action="store_true",
        help="with --summary: the counts as one JSON line",
    )
    s.set_defaults(fn=handlers["logs"])
    return p
