#!/usr/bin/env bash
# Exit codes:
#   0  the artifacts were written; their paths are on stdout
#   2  usage error, rejected argument, or a missing prerequisite

set -uo pipefail

PROG="assemble.sh"

die() {
  printf '%s: %s\n' "$PROG" "$1" >&2
  exit 2
}

usage() {
  cat <<'EOF'
assemble.sh — §7 assembly and the report.md rendering for audit-pass.

  assemble.sh assemble --run-dir <dir> [--out-dir <dir>] [--meta <json-file>]
  assemble.sh render   --findings <path> [--out <path>]
  assemble.sh epoch    --run-dir <dir>

assemble reads the highest-epoch findings.partial.<epoch>.jsonl, takes per lane
the highest-ordinal attempt carrying a terminating record, and writes
findings.json plus report.md. render re-renders report.md from an existing
findings.json. epoch prints the highest epoch present.
EOF
}

require_python() {
  command -v python3 >/dev/null 2>&1 ||
    die "python3 is required for assembly; without it the run performs §7's selection itself"
}

highest_epoch() {
  local run_dir="$1" f base ep best=""
  for f in "$run_dir"/findings.partial.*.jsonl; do
    [[ -e "$f" ]] || continue
    base="${f##*/}"
    ep="${base#findings.partial.}"
    ep="${ep%.jsonl}"
    [[ "$ep" =~ ^[0-9]+$ ]] || continue
    if [[ -z "$best" || "$ep" -gt "$best" ]]; then
      best="$ep"
    fi
  done
  printf '%s' "$best"
}

require_run_dir() {
  [[ -n "$1" ]] || die "--run-dir is required"
  [[ -d "$1" ]] || die "--run-dir is not a directory: $1"
}

require_epoch() {
  EPOCH="$(highest_epoch "$1")"
  [[ -n "$EPOCH" ]] || die "no findings.partial.<epoch>.jsonl under $1"
}

cmd_epoch() {
  local run_dir=""
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --run-dir) run_dir="${2-}" ;;
      *) die "unknown argument: $1" ;;
    esac
    [[ $# -ge 2 ]] || die "$1 needs a value"
    shift 2
  done
  require_run_dir "$run_dir"
  require_epoch "$run_dir"
  printf '%s\n' "$EPOCH"
}

cmd_assemble() {
  local run_dir="" out_dir="" meta=""
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --run-dir) run_dir="${2-}" ;;
      --out-dir) out_dir="${2-}" ;;
      --meta) meta="${2-}" ;;
      *) die "unknown argument: $1" ;;
    esac
    [[ $# -ge 2 ]] || die "$1 needs a value"
    shift 2
  done
  require_run_dir "$run_dir"
  [[ -z "$meta" || -r "$meta" ]] || die "--meta is not readable: $meta"
  require_python
  require_epoch "$run_dir"

  [[ -n "$out_dir" ]] || out_dir="$run_dir"
  mkdir -p "$out_dir" || die "could not create --out-dir: $out_dir"

  AP_PARTIAL="$run_dir/findings.partial.$EPOCH.jsonl" AP_EPOCH="$EPOCH" AP_META="$meta" \
    AP_OUT="$out_dir" python3 -I - <<'PY' || die "assembly failed"
import json
import os
import sys

partial = os.environ["AP_PARTIAL"]
epoch = int(os.environ["AP_EPOCH"])
meta_path = os.environ.get("AP_META") or ""
out_dir = os.environ["AP_OUT"]

OWNERSHIP = "audit-pass/report/v1"
SCHEMA_VERSION = "audit-pass/findings/1"

meta = {}
if meta_path:
    with open(meta_path, encoding="utf-8") as fh:
        meta = json.load(fh)

rows = []
with open(partial, encoding="utf-8") as fh:
    for lineno, line in enumerate(fh, 1):
        line = line.strip()
        if not line:
            continue
        try:
            rows.append(json.loads(line))
        except Exception as exc:
            # A malformed row in an append-only artifact is permanent, and
            # assembly is one of its only two readers. Refusing here is what
            # keeps a quoting slip from silently costing a lane's findings.
            sys.stderr.write(
                "assemble.sh: %s line %d is not well-formed JSON: %s\n" % (partial, lineno, exc)
            )
            sys.exit(2)


def attempt_key(row):
    att = row.get("attempt") or {}
    if isinstance(att, dict):
        return (att.get("lane"), att.get("ordinal"))
    if isinstance(att, list) and len(att) == 2:
        return (att[0], att[1])
    return (row.get("lane"), None)


# Per lane, the highest-ordinal attempt that HAS a terminating record. An
# attempt with a start record and no terminator is abandoned by definition,
# whatever it managed to append, so every other attempt's rows are discarded
# outright rather than merged.
terminated = {}
for row in rows:
    if row.get("record") != "terminator":
        continue
    lane, ordinal = attempt_key(row)
    if lane is None:
        continue
    ordinal = ordinal if isinstance(ordinal, int) else 0
    prev = terminated.get(lane)
    if prev is None or ordinal > prev[0]:
        terminated[lane] = (ordinal, row)

# A supersession record names the lane and the ordinal it retires, so the
# retirement is in the artifact rather than inferred from ordering. It is read
# for the report, never for the selection: the highest terminated ordinal
# already decides that, and deriving it twice invites the two to disagree.
superseded = [r for r in rows if r.get("record") == "supersession"]

sections = {
    "inventory": [],
    "mechanical": [],
    "behavioral": [],
    "suppressed": [],
    "notes": [],
    "delegated": [],
    "skipped": [],
    "verification": [],
}

TIER_SECTION = {
    "derived": "mechanical",
    "judged": "behavioral",
    "delegated": "delegated",
    "note": "notes",
}

lane_states = {}
for lane, (ordinal, term) in sorted(terminated.items()):
    state = term.get("state", "complete")
    lane_states[lane] = {
        "lane": lane,
        "attempt": ordinal,
        "state": state,
        # `open` is an ASSEMBLY TERMINATOR, not a completion: it lets assembly
        # render the lane while leaving it incomplete so --resume re-runs it.
        "complete": state not in ("open", "skipped"),
        "verification": term.get("verification", "skipped"),
    }
    for key in ("skipped", "suppressed", "inventory"):
        sections[key].extend(term.get(key) or [])

for row in rows:
    kind = row.get("record")
    if kind not in ("finding", "note"):
        continue
    lane, ordinal = attempt_key(row)
    winner = terminated.get(lane)
    if winner is None:
        continue
    if (ordinal if isinstance(ordinal, int) else 0) != winner[0]:
        continue
    tier = "note" if kind == "note" else row.get("tier", "judged")
    sections[TIER_SECTION.get(tier, "behavioral")].append(row)

for lane, info in sorted(lane_states.items()):
    sections["verification"].append({"lane": lane, "mode": info["verification"]})

doc = {
    "ownership": OWNERSHIP,
    "schemaVersion": SCHEMA_VERSION,
    "run": meta.get("run", {}),
    "target": meta.get("target", "unknown"),
    "epoch": epoch,
    "partialScope": bool(meta.get("partialScope", False)),
    "lanes": sorted(lane_states.values(), key=lambda r: r["lane"]),
    "superseded": superseded,
    "gate": meta.get("gate", {"verdict": "unknown"}),
    "comparability": meta.get("comparability", {"verdict": "unknown"}),
    "catalogs": meta.get("catalogs", []),
    "sections": sections,
}

findings_path = os.path.join(out_dir, "findings.json")
with open(findings_path, "w", encoding="utf-8") as fh:
    json.dump(doc, fh, indent=2, sort_keys=True)
    fh.write("\n")

print(findings_path)
PY

  render_report "$out_dir/findings.json" "$out_dir/report.md"
  printf '%s\n' "$out_dir/report.md"
}

render_report() {
  require_python
  AP_FINDINGS="$1" AP_REPORT="$2" python3 -I - <<'PY' || die "rendering failed"
import json
import os
import re

findings_path = os.environ["AP_FINDINGS"]
report_path = os.environ["AP_REPORT"]

with open(findings_path, encoding="utf-8") as fh:
    doc = json.load(fh)

sections = doc.get("sections", {})
lanes = doc.get("lanes", [])
run = doc.get("run", {}) or {}
gate = doc.get("gate", {}) or {}
comparability = doc.get("comparability", {}) or {}

TIERS = [("mechanical", "derived tier"), ("behavioral", "judged tier")]
ORDER = ["notes", "suppressed", "delegated", "skipped", "verification", "inventory"]
# Most severe first. A severity outside this ladder is still counted, sorted in
# after it, rather than dropped: a headline that silently omits a count is the
# defect this ordering exists to avoid.
SEVERITY_ORDER = ["blocker", "error", "warning", "warn", "info", "unspecified"]


def one_line(value):
    return " ".join("".join(c if c.isprintable() else " " for c in str(value)).split())


def code(value):
    """A row can quote the audited files, so each value goes in as one line of
    code and cannot add report markup."""
    return "`%s`" % " ".join(one_line(value).replace("`", "'").split())


def cell(value):
    """`code` in a table row, where only an escaped `|` stays in the cell."""
    return re.sub(r"(?<!\\)\\*\|", r"\\|", code(value))


def word(value):
    """A name inside other markup: one line, with its own markup escaped."""
    return re.sub(r"([\\*_~\[\]<>&])", r"\\\1", code(value)[1:-1])


BLOCK_START_RE = re.compile(r"#{1,6}(?:\s|$)|[-+*](?:\s|$)|([-*_])(?:\s*\1)+\s*$|[>|]|```|~~~")  # portability-ok: a Python pattern, not grep or sed


def text(value):
    """Prose stays text, on one line that starts no heading, list, quote,
    rule or code block, and holds no Markdown link, image or HTML tag."""
    line = re.sub(r"(?<!\\)\\*([\[<])", r"\\\1", one_line(value))
    line = re.sub(r"^(\d{1,9})([.)])(?=\s|$)", r"\1\\\2", line)  # portability-ok: a Python pattern, not grep or sed
    return "\\" + line if BLOCK_START_RE.match(line) else line


def lane_of(row):
    attempt = row.get("attempt")
    return row.get("lane") or (attempt.get("lane") if isinstance(attempt, dict) else None) or "unknown"


out = []
# The ownership line is FIRST, because §2 decides whether a destination path is
# ours by the artifact's own identifying header and never by its filename.
out.append("<!-- %s -->" % doc.get("ownership", "audit-pass/report/v1"))
out.append("")
out.append("# audit-pass report")
out.append("")

out.append("## Header")
out.append("")
out.append("| | |")
out.append("|---|---|")
out.append("| Run | %s |" % cell(run.get("id", "unknown")))
out.append("| Target | %s |" % cell(doc.get("target", "unknown")))
out.append("| Report directory | %s |" % cell(os.path.dirname(os.path.abspath(report_path))))
out.append("| HEAD at scan baseline | %s |" % cell(run.get("headBaseline", "unknown")))
out.append("| HEAD at audit endpoint | %s |" % cell(run.get("headEndpoint", "unknown")))
out.append("| Harness | %s |" % cell(run.get("harness", "unknown")))
out.append("| Arguments | %s |" % cell(run.get("arguments", "none")))
lane_names = ", ".join(cell(lane["lane"]) for lane in lanes) or "none"
# A narrowed run is marked here, so no later reader mistakes it for a full pass.
scope_prefix = "partial-scope: " if doc.get("partialScope") else ""
out.append("| Lane set | %s%s |" % (scope_prefix, lane_names))
out.append("")

out.append("## Verdict")
out.append("")
out.append("- Determinism gate: **%s**" % word(gate.get("verdict", "unknown")))
if gate.get("reason"):
    out.append("  - %s" % text(gate["reason"]))
out.append("- Comparability: **%s**" % word(comparability.get("verdict", "unknown")))
if comparability.get("movedInput"):
    out.append("  - input that moved: %s" % code(comparability["movedInput"]))
props = gate.get("properties") or {}
if props:
    for name in sorted(props):
        out.append("- %s: **%s**" % (code(name), word(props[name])))
else:
    out.append("- P1-P6: **not evaluated**, no verdict supplied")
out.append("")

counts = {name: len(sections.get(name, []) or []) for name in sections}

# §7 requires the headline to carry counts per tier AND per severity. This line
# is what the run prints inline, so a severity distribution missing from it is a
# distribution nobody sees without opening the report and recounting it. The
# order is the known ladder first, then any severity a lane emitted that is not
# on it, sorted, so an unrecognized value is still counted and still stable.
by_severity = {}
for tier_key, _label in TIERS:
    for row in sections.get(tier_key) or []:
        name = word(row.get("severity") or "unspecified")
        by_severity[name] = by_severity.get(name, 0) + 1
ranked = [s for s in SEVERITY_ORDER if s in by_severity]
ranked += sorted(s for s in by_severity if s not in SEVERITY_ORDER)
severity_part = ", ".join("%d %s" % (by_severity[s], s) for s in ranked) or "none"

headline = (
    "%d derived, %d judged (by severity: %s), %d notes, %d suppressed, "
    "%d skipped, across %d lanes"
    % (
        counts.get("mechanical", 0),
        counts.get("behavioral", 0),
        severity_part,
        counts.get("notes", 0),
        counts.get("suppressed", 0),
        counts.get("skipped", 0),
        len(lanes),
    )
)
out.append("## Headline")
out.append("")
out.append(headline)
out.append("")


def render_finding(row):
    ident = row.get("identity") or {}
    sites = ident.get("sites") or []
    where = ", ".join(
        "%s @ %s" % (code(s.get("surface")), code(s.get("anchor/v1", s.get("anchor")))) for s in sites
    )
    bits = [
        "- **%s** %s" % (word(row.get("severity") or "unspecified"), code(ident.get("check", "unknown"))),
        "  - claim: %s" % code(ident.get("claim", "unknown")),
        "  - site: %s" % (where or "none"),
        "  - id: %s" % code(row.get("finding_id/v1", row.get("finding_id", "unknown"))),
    ]
    if row.get("group"):
        bits.append("  - group: %s" % code(row["group"]))
    if one_line(row.get("prose") or ""):
        bits.append("  - %s" % text(row["prose"]))
    elif row.get("detail"):
        bits.append("  - %s" % code(row["detail"]))
    return bits


for key, label in TIERS:
    out.append("## Findings, %s" % label)
    out.append("")
    rows = sections.get(key) or []
    if not rows:
        # Rendered even when empty. An absent section and an empty one look
        # identical on the page and mean opposite things.
        out.append("none")
    else:
        by_lane = {}
        for row in rows:
            by_lane.setdefault(word(lane_of(row)), []).append(row)
        for lane in sorted(by_lane):
            out.append("### %s" % lane)
            out.append("")
            for row in by_lane[lane]:
                out.extend(render_finding(row))
            out.append("")
    out.append("")

for key in ORDER:
    out.append("## %s" % key.capitalize())
    out.append("")
    rows = sections.get(key) or []
    if not rows:
        out.append("none")
    else:
        for row in rows:
            if isinstance(row, dict):
                out.append("- " + ", ".join("%s: %s" % (code(k), code(row[k])) for k in sorted(row)))
            else:
                out.append("- %s" % text(row))
    out.append("")

with open(report_path, "w", encoding="utf-8") as fh:
    fh.write("\n".join(out).rstrip("\n") + "\n")

print(headline)
PY
}

cmd_render() {
  local findings="" out=""
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --findings) findings="${2-}" ;;
      --out) out="${2-}" ;;
      *) die "unknown argument: $1" ;;
    esac
    [[ $# -ge 2 ]] || die "$1 needs a value"
    shift 2
  done
  [[ -n "$findings" ]] || die "--findings is required"
  [[ -r "$findings" ]] || die "--findings is not readable: $findings"
  [[ -n "$out" ]] || out="$(dirname "$findings")/report.md"

  render_report "$findings" "$out"
  printf '%s\n' "$out"
}

main() {
  [[ $# -ge 1 ]] || {
    usage >&2
    exit 2
  }
  local cmd="$1"
  shift
  case "$cmd" in
    assemble) cmd_assemble "$@" ;;
    render) cmd_render "$@" ;;
    epoch) cmd_epoch "$@" ;;
    --help | -h | help)
      usage
      exit 0
      ;;
    *)
      usage >&2
      exit 2
      ;;
  esac
}

main "$@"
