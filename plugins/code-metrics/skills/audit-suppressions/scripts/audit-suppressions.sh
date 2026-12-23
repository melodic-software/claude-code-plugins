#!/usr/bin/env bash
set -uo pipefail

USAGE="$(
  cat <<'EOF'
/code-metrics:audit-suppressions entry point: every lint and type-checker suppression in scope,
with its rule ids, its reason, and whether it names a listed correctness rule.
  audit-suppressions.sh [--json | --findings [--memory-dir <dir>]] [--include-configs] [--unattended] [--repo <dir>] [--all] [--base <ref>] [--config <resolved.json>] [<path>...]
  --json                    print the document (or candidate-handoff/v1 with --unattended) instead of the report
  --include-configs         also audit linter/formatter/scanner config files for rule disables and path exclusions
  --unattended              strictly read-only; writes no persisted report and emits candidate-handoff/v1 with --json
  --repo <dir>              anchor the scan inside <dir> without writing to it
  --findings                also write a review-findings file and print its path
  --memory-dir <dir>        memory dir for --findings (default .work under the repository root)
  --all                     scan whole files, not only the lines the change adds
  --base <ref>              measure the change from the merge-base with <ref>
  --config <resolved.json>  a resolved configuration
Exit 0 report produced, 2 usage error or a scan that failed.
EOF
)"

SCRIPT_DIR="$(cd "${BASH_SOURCE[0]%/*}" && pwd)"
PLUGIN_ROOT="${CLAUDE_PLUGIN_ROOT:-$(cd "$SCRIPT_DIR/../../.." && pwd)}"
DISPATCH="$PLUGIN_ROOT/scripts/dispatch.sh"
SCANNER="$SCRIPT_DIR/suppression-scan.py"
CONFIG_SCANNER="$SCRIPT_DIR/config-exclusion-scan.py"
# shellcheck source=plugins/code-metrics/scripts/entry-common.sh
source "$PLUGIN_ROOT/scripts/entry-common.sh"

die_usage() {
  printf 'audit-suppressions.sh: %s\n' "$1" >&2
  exit 2
}

JSON=0
FINDINGS=0
INCLUDE_CONFIGS=0
UNATTENDED=0
CM_REPO=""
MEMORY_DIR=.work
ARGS=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    --json)
      JSON=1
      shift
      ;;
    --include-configs)
      INCLUDE_CONFIGS=1
      shift
      ;;
    --unattended)
      UNATTENDED=1
      shift
      ;;
    --repo)
      [[ $# -ge 2 && -n "$2" ]] || die_usage "--repo needs a directory path"
      CM_REPO="$2"
      shift 2
      ;;
    --findings)
      FINDINGS=1
      shift
      ;;
    --memory-dir)
      [[ $# -ge 2 && -n "$2" ]] || die_usage "--memory-dir needs a value"
      MEMORY_DIR="$2"
      shift 2
      ;;
    --user-file)
      cm_set_user_file "$@" || exit 2
      shift 2
      ;;
    --help | -h)
      cm_usage_banner --usage "$USAGE"
      exit 0
      ;;
    *)
      ARGS+=("$1")
      shift
      ;;
  esac
done

if [[ "$UNATTENDED" -eq 1 && "$FINDINGS" -eq 1 ]]; then
  die_usage "--findings writes a file and cannot be combined with --unattended"
fi

if [[ -n "$CM_REPO" ]]; then
  cm_abs_forwarded_args ${ARGS[@]+"${ARGS[@]}"}
  ARGS=(${CM_NORMALIZED_ARGS[@]+"${CM_NORMALIZED_ARGS[@]}"})
  cm_enter_repo "$CM_REPO"
fi

BRANCH=""
if [[ "$FINDINGS" -eq 1 ]]; then
  [[ "$JSON" -eq 0 ]] || die_usage "--findings prints the markdown report; drop --json"
  BRANCH="$(git branch --show-current 2>/dev/null || true)"
  [[ -n "$BRANCH" ]] || die_usage "--findings: no current branch (detached HEAD or not a git repository); no findings file written"
fi

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
# shellcheck source=plugins/code-metrics/scripts/python-resolve.sh
source "$PLUGIN_ROOT/scripts/python-resolve.sh"
if ! cm_resolve_python; then
  die_usage "Python ${CM_PYTHON_FLOOR}+ not found (tried python3, python, py -3); it is a required prerequisite"
fi
START_MS="$("${PY[@]}" -I -c 'import time; print(int(time.time() * 1000))')"

cm_split_config ${ARGS[@]+"${ARGS[@]}"}
if [[ -z "$CM_CONFIG" ]]; then
  CM_CONFIG="$WORK/config.json"
  cm_resolve_config "$CM_CONFIG" || exit 2
fi

MODE=change
BASE=""
BASE_SET=0
set -- "${CM_PASS_ARGS[@]}"
while [[ $# -gt 0 ]]; do
  case "$1" in
    --all) MODE=all ;;
    --base)
      [[ $# -ge 2 ]] || die_usage "--base needs a value"
      BASE="$2"
      BASE_SET=1
      shift
      ;;
    --) MODE=paths ;;
    -*) die_usage "unknown option: $1" ;;
    *) [[ "$MODE" == all ]] || MODE=paths ;;
  esac
  shift
done
if ! cfg="$("${PY[@]}" -I -c '
import json, sys
try:
    scope = json.load(open(sys.argv[1], encoding="utf-8")).get("scope") or {}
    base = scope.get("base")
except (OSError, ValueError, AttributeError) as exc:
    sys.exit(f"audit-suppressions: cannot read the configuration {sys.argv[1]}: {exc}")
print(scope.get("default") or "change", base.strip() if isinstance(base, str) and base.strip() else "auto")
' "$CM_CONFIG")"; then
  exit 2
fi
read -r CFG_DEFAULT CFG_BASE <<<"$cfg"
if [[ "$MODE" == change && "$BASE_SET" -eq 0 && "$CFG_DEFAULT" == all ]]; then MODE=all; fi
[[ "$BASE_SET" -eq 1 ]] || BASE="$CFG_BASE"

BASE_SHA=""
INLINE_SKIPPED_REASON=""
if [[ "$MODE" == change ]]; then
  if [[ "$BASE" == auto ]]; then
    BASE="$(git symbolic-ref --quiet --short refs/remotes/origin/HEAD 2>/dev/null || true)"
    if [[ -z "$BASE" ]]; then
      for candidate in origin/main origin/master main master; do # portability-ok: probed only after the origin/HEAD symbolic-ref read above finds nothing; --base overrides
        if git rev-parse --verify --quiet "$candidate" >/dev/null; then
          BASE="$candidate"
          break
        fi
      done
    fi
    if [[ -z "$BASE" ]]; then
      if [[ "$UNATTENDED" -eq 1 && "$JSON" -eq 1 ]]; then
        INLINE_SKIPPED_REASON="cannot find a default branch for the merge-base"
      else
        die_usage "cannot find a default branch for the merge-base; pass --base <ref>"
      fi
    fi
  fi
  if [[ -z "$INLINE_SKIPPED_REASON" ]]; then
    [[ "$BASE" != -* ]] || die_usage "a base ref must not start with '-': $BASE"
    BASE_SHA="$(git merge-base HEAD "$BASE" 2>/dev/null || true)"
    if [[ -z "$BASE_SHA" ]]; then
      if [[ "$UNATTENDED" -eq 1 && "$JSON" -eq 1 ]]; then
        INLINE_SKIPPED_REASON="no merge-base between HEAD and $BASE"
      else
        die_usage "no merge-base between HEAD and $BASE; pass --base <ref>"
      fi
    fi
  fi
fi

if [[ -z "$INLINE_SKIPPED_REASON" ]]; then
  bash "$DISPATCH" audit-suppressions --measures file_lines --print-scope --config "$CM_CONFIG" \
    "${CM_PASS_ARGS[@]}" >"$WORK/languages" || exit 2
  cut -f2- "$WORK/languages" >"$WORK/scope"
else
  : >"$WORK/languages"
  : >"$WORK/scope"
fi

SCAN_ARGS=(--paths-from "$WORK/scope")
if [[ -n "$BASE_SHA" ]]; then
  SCAN_ARGS+=(--diff "$BASE_SHA")
fi

"${PY[@]}" -I -c '
import json, sys
config = json.load(open(sys.argv[1], encoding="utf-8"))
rules = (config.get("suppressions") or {}).get("correctness_rules") or []
print("\n".join(str(r) for r in rules if str(r).strip()))
' "$CM_CONFIG" >"$WORK/rules" || exit 2
SCAN_ARGS+=(--correctness-rules "$WORK/rules" --unread-to "$WORK/unread")

if [[ -z "$INLINE_SKIPPED_REASON" && -s "$WORK/scope" ]]; then
  "${PY[@]}" "$SCANNER" "${SCAN_ARGS[@]}" >"$WORK/found.json" || exit 2
else
  printf '[]\n' >"$WORK/found.json"
  : >"$WORK/unread"
fi

if [[ "$INCLUDE_CONFIGS" -eq 1 ]]; then
  "${PY[@]}" "$CONFIG_SCANNER" --repo "$PWD" --json >"$WORK/configs.json" || exit 2
else
  printf '{"config_files":[],"counts":{"exclusions":0,"unjustified":0},"exclusions":[],"gaps":[]}\n' >"$WORK/configs.json"
fi

"${PY[@]}" -I -c '
import datetime, json, sys
config_path, found_path, mode, base, scope_path, unread_path, configs_path, include_configs = sys.argv[1:9]
config = json.load(open(config_path, encoding="utf-8"))
found = json.load(open(found_path, encoding="utf-8"))
configs = json.load(open(configs_path, encoding="utf-8"))
with open(unread_path, encoding="utf-8", errors="replace") as handle:
    unread = [line.rstrip("\n") for line in handle if line.strip()]
with open(scope_path, encoding="utf-8", errors="replace") as handle:
    files = sum(1 for line in handle if line.strip())
rules = (config.get("suppressions") or {}).get("correctness_rules") or []
layer = (config.get("_layers") or {}).get("suppressions.correctness_rules", "bundled default")
doc = {
    "schema": "code-metrics/suppressions/v1",
    "skill": "audit-suppressions",
    "generated_at": datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
    "scope": {"mode": mode, "base": base[:12] or None, "files": files},
    "correctness_rules": {"rules": [str(r) for r in rules], "layer": layer},
    "counts": {
        "suppressions": len(found),
        "unjustified": sum(1 for r in found if not r["justified"]),
        "correctness": sum(1 for r in found if r.get("correctness")),
    },
    "suppressions": found,
    "unread": unread,
}
if include_configs == "1":
    doc["counts"]["config_exclusions"] = configs["counts"]["exclusions"]
    doc["counts"]["config_exclusions_unjustified"] = configs["counts"]["unjustified"]
    doc["config_files"] = configs["config_files"]
    doc["config_exclusions"] = configs["exclusions"]
print(json.dumps(doc, indent=2))
' "$CM_CONFIG" "$WORK/found.json" "$MODE" "$BASE_SHA" "$WORK/scope" "$WORK/unread" "$WORK/configs.json" "$INCLUDE_CONFIGS" >"$WORK/report.json" || exit 2

if [[ "$JSON" -eq 1 && "$UNATTENDED" -eq 1 ]]; then
  "${PY[@]}" -I -c '
import json, os, re, subprocess, sys, time

report_path, configs_path, start_ms_str, include_configs, inline_gap, cwd = sys.argv[1:7]
doc = json.load(open(report_path, encoding="utf-8"))
configs = json.load(open(configs_path, encoding="utf-8"))

def repo_identity(root):
    try:
        done = subprocess.run(
            ["git", "-C", root, "remote", "get-url", "origin"],
            capture_output=True, text=True, check=False,
        )
        if done.returncode == 0:
            m = re.search(r"[:/]([^/:]+/[^/]+?)(?:\.git)?$", done.stdout.strip())
            if m:
                return m.group(1)
    except OSError:
        pass
    try:
        top = subprocess.run(
            ["git", "-C", root, "rev-parse", "--show-toplevel"],
            capture_output=True, text=True, check=False,
        )
        if top.returncode == 0 and top.stdout.strip():
            return os.path.realpath(top.stdout.strip())
    except OSError:
        pass
    return os.path.realpath(root)

candidates = []
gaps = []
if inline_gap:
    gaps.append({"code": "no-merge-base", "surface": "inline-suppressions", "detail": inline_gap})

for r in doc.get("suppressions", []):
    if r.get("justified"):
        continue
    rel = str(r["file"]).replace("\\", "/")
    if rel.startswith("/") or rel == ".." or rel.startswith("../"):
        rel = "."
    rules_label = ",".join(r.get("rules") or []) or "unspecified"
    missing = "reason" if not r.get("reason") else "rule-id"
    candidates.append({
        "id": "suppression:%s:%s:%d:%s" % (r["tool"], rel, r["line"], missing),
        "dimension": "unjustified-suppression",
        "summary": "Unjustified %s suppression (%s) in %s:%d" % (r["tool"], rules_label, rel, r["line"]),
        "locations": [{"path": rel, "line": int(r["line"])}],
        "evidence": "%s suppression of %s is missing %s." % (r["tool"], rules_label, missing),
        "rung": 3,
        "confidence": "medium-low",
        "metrics": {
            "tool": r["tool"],
            "rules": r.get("rules") or [],
            "justified": False,
            "correctness": bool(r.get("correctness", False)),
            "reason": r.get("reason"),
        },
        "size_hint": "S",
        "human_gated": True,
    })

if include_configs == "1":
    gaps.extend(configs.get("gaps") or [])
    for e in configs.get("exclusions", []):
        if e.get("justified"):
            continue
        rel = str(e["file"]).replace("\\", "/")
        if rel.startswith("/") or rel == ".." or rel.startswith("../"):
            rel = "."
        rule_part = ",".join(e.get("rules") or []) or e.get("target") or "entry"
        candidates.append({
            "id": "config-exclusion:%s:%s:%d:%s:%s" % (e["tool"], rel, e["line"], e["kind"], rule_part),
            "dimension": "config-exclusion",
            "summary": "Unjustified %s %s (%s) in %s:%d" % (e["tool"], e["kind"], rule_part, rel, e["line"]),
            "locations": [{"path": rel, "line": int(e["line"])}],
            "evidence": "%s %s for %s has no adjacent comment explaining why it is excluded." % (e["tool"], e["kind"], rule_part),
            "rung": 3,
            "confidence": "medium-low",
            "metrics": e,
            "size_hint": "S",
            "human_gated": True,
        })

if not gaps:
    status = "ok"
elif candidates or include_configs == "1":
    status = "partial"
else:
    status = "gap"
if status == "gap":
    candidates = []

elapsed_ms = max(0, int(time.time() * 1000) - int(start_ms_str))
print(json.dumps({
    "schema_version": "candidate-handoff/v1",
    "producer": {
        "plugin": "code-metrics",
        "skill": "audit-suppressions",
        "script": "skills/audit-suppressions/scripts/audit-suppressions.sh",
    },
    "repo": repo_identity(cwd),
    "status": status,
    "elapsed_ms": elapsed_ms,
    "candidates": candidates,
    "gaps": gaps,
}, indent=2))
' "$WORK/report.json" "$WORK/configs.json" "$START_MS" "$INCLUDE_CONFIGS" "$INLINE_SKIPPED_REASON" "$PWD" || exit 2
  exit 0
fi

if [[ "$JSON" -eq 1 ]]; then
  cat "$WORK/report.json"
  exit 0
fi

KEPT=""
if [[ "$UNATTENDED" -eq 0 ]]; then
  # shellcheck source=plugins/code-metrics/scripts/persist-report.sh
  source "$PLUGIN_ROOT/scripts/persist-report.sh"
  KEPT="$(cm_persist_report audit-suppressions "$WORK/report.json")" || KEPT=""
fi

# shellcheck disable=SC2016 # the backticks are Markdown code spans in Python source, not substitutions
"${PY[@]}" -I -c '
import json, sys
doc = json.load(open(sys.argv[1], encoding="utf-8"))
kept = sys.argv[2]
CAP = 200

def cell(value):
    return str(value).replace("\\", "\\\\").replace("|", "\\|").replace("`", "\\`")

scope, counts = doc["scope"], doc["counts"]
where = {"change": "lines added since %s" % scope["base"], "all": "the whole tree", "paths": "the named paths"}[scope["mode"]]
print("# Suppressions: %s (%d files in scope)\n" % (where, scope["files"]))
listed = doc["correctness_rules"]
summary = "%d suppressions, %d without a reason (or without a rule id where the tool can name one)" % (
    counts["suppressions"], counts["unjustified"])
if listed["rules"]:
    summary += ", %d naming a correctness rule" % counts["correctness"]
print(summary + ".\n")
if listed["rules"]:
    print("Correctness rules (%s): %s\n" % (listed["layer"], ", ".join("`%s`" % cell(r) for r in listed["rules"])))
else:
    print("Correctness rules: none listed (`suppressions.correctness_rules`).\n")
rows = sorted(doc["suppressions"], key=lambda r: (not r.get("correctness"), r["justified"], r["file"], r["line"]))
limit = min(sum(1 for r in rows if r.get("correctness") or not r["justified"]) + 20, CAP)
if rows:
    print("| File | Line | Tool | Rules | Justified | Correctness | Reason |")
    print("|---|---|---|---|---|---|---|")
    for r in rows[:limit]:
        print("| %s | %d | %s | %s | %s | %s | %s |" % (
            cell(r["file"]), r["line"], r["tool"], cell(", ".join(r["rules"]) or "-"),
            "yes" if r["justified"] else "no", "yes" if r.get("correctness") else "no",
            cell(r["reason"] or "-")))
    if len(rows) > limit:
        print("\n%d more rows, each with a reason, are in the document." % (len(rows) - limit)
              if limit < CAP else "\n%d more rows are in the document." % (len(rows) - limit))
cfg_rows = doc.get("config_exclusions")
if cfg_rows is not None:
    print("\n## Config exclusions (%d total, %d without a reason)\n" % (
        counts.get("config_exclusions", 0), counts.get("config_exclusions_unjustified", 0)))
    if cfg_rows:
        print("| File | Line | Tool | Kind | Rules | Target | Justified | Reason |")
        print("|---|---|---|---|---|---|---|---|")
        for e in cfg_rows[:CAP]:
            print("| %s | %d | %s | %s | %s | %s | %s | %s |" % (
                cell(e["file"]), e["line"], e["tool"], e["kind"],
                cell(", ".join(e["rules"]) or "-"), cell(e.get("target") or "-"),
                "yes" if e["justified"] else "no", cell(e.get("reason") or "-")))
unread = doc.get("unread") or []
if unread:
    UNREAD_CAP = 50
    names = ", ".join("`%s`" % cell(p) for p in unread[:UNREAD_CAP])
    more = " and %d more in the document" % (len(unread) - UNREAD_CAP) if len(unread) > UNREAD_CAP else ""
    print("\nNot read (the scanner has no file kind for them): %d files: %s%s." % (len(unread), names, more))
if kept:
    print("\nDocument: %s" % kept)
elif len(rows) > limit:
    print("\nRe-run with --json for every row.")
' "$WORK/report.json" "$KEPT" || exit 2

[[ "$FINDINGS" -eq 1 ]] || exit 0

ROOT="$(git rev-parse --show-toplevel 2>/dev/null)" || die_usage "--findings: not inside a git repository"
# shellcheck disable=SC2016 # the backticks are Markdown code spans in Python source, not substitutions
"${PY[@]}" -I -c '
import datetime, json, os, re, sys

doc_path, branch, root, memory_dir = sys.argv[1:5]
doc = json.load(open(doc_path, encoding="utf-8"))
scope = doc["scope"]
if scope["files"] == 0:
    print("\nNo findings file: 0 files in scope, so the run examined nothing to record.")
    sys.exit(0)

SURFACE = "code-metrics:audit-suppressions"
NO_REASON = "code-metrics/audit-suppressions/rule-no-reason"
NO_RULE_ID = "code-metrics/audit-suppressions/rule-no-rule-id"
TIER = "IMPORTANT"  # both rules, per their crosswalk rows
DEFAULT_SLOT = "in a comment after the directive on the same line"
UNNAMED = {"istanbul", "c8", "coverage.py", "gitleaks"}  # directives whose syntax names no rule
SLOTS = {
    "eslint": "after ` -- ` at the end of the directive",
    "rubocop": "after ` -- ` at the end of the directive",
    "csharp": "in the `Justification` argument of the attribute",
    "csharp-pragma": "in a `//` comment after the pragma on the same line",
    "powershell": "in a `Justification` argument on the attribute",
    "markdownlint": "in a second `<!-- -->` comment on the same line",
}


def cell(value):
    text = str(value).replace("\\", "\\\\").replace("|", "\\|")
    return text.replace("\r", " ").replace("\n", " ")


def subject(r):
    if r["rules"]:
        return "%s suppression of %s" % (r["tool"], ", ".join(r["rules"]))
    if r["tool"] == "typescript":
        return "typescript directive (it cannot name an error code)"
    if r["tool"] in UNNAMED:
        return "%s directive (it cannot name a rule)" % r["tool"]
    return "%s suppression naming no rule id" % r["tool"]


def is_pragma(rel, line):
    # A C# pragma has no Justification argument, so its reason slot differs
    # from the attribute form the scanner reports under the same tool name.
    try:
        with open(os.path.join(root, rel), encoding="utf-8", errors="replace") as handle:
            for number, text in enumerate(handle, 1):
                if number == line:
                    # portability-ok: a Python re pattern in the embedded program, not a grep or sed regex
                    return re.match(r"\s*#\s*pragma\s+warning\s+disable\b", text) is not None
    except OSError:
        pass
    return False


def action_no_reason(r, rel):
    if r["tool"] == "typescript":
        return ("Decide whether the silenced error is a false positive. If it is, write the reason as "
                "text after the directive on the same line; if it is not, fix the code and delete the directive.")
    if r["tool"] in UNNAMED:
        return ("Decide whether switching this check off is justified. If it is, write the reason as "
                "text after the directive on the same line; if it is not, fix the code and delete the directive.")
    name = "" if r["rules"] else "name the rule id it silences in the directive and "
    tool = "csharp-pragma" if r["tool"] == "csharp" and is_pragma(rel, r["line"]) else r["tool"]
    return ("Decide whether the silenced check is a false positive. If it is, %swrite the reason %s; "
            "if it is not, fix the code and delete the suppression." % (name, SLOTS.get(tool, DEFAULT_SLOT)))


ACTION_NO_RULE_ID = ("The directive silences every rule the tool checks on its span. Name the rule id the stated "
                     "reason is about in the directive; if the reason covers no single rule, fix the code and "
                     "delete the suppression.")


# The scanner prints paths relative to the repository root; one outside it
# cannot be a repo-relative Location, so it is counted rather than emitted.
root = os.path.realpath(root)
rows, outside = [], 0
declined = {"reason-on-line": 0, "rule-id-on-line": 0, "tool-names-no-rule": 0}
for r in doc["suppressions"]:
    rel = os.path.relpath(os.path.normpath(os.path.join(root, r["file"])), root).replace(os.sep, "/")
    if rel == ".." or rel.startswith("../"):
        outside += 1
        continue
    where = "%s:%d" % (rel, r["line"])
    if not r["reason"]:
        rows.append((rel, r["line"], where, "%s: %s, no reason on the line" % (NO_REASON, subject(r)), action_no_reason(r, rel)))
        continue
    declined["reason-on-line"] += 1
    if not r["justified"]:
        rows.append((rel, r["line"], where, "%s: %s, reason \"%s\"" % (NO_RULE_ID, subject(r), r["reason"]), ACTION_NO_RULE_ID))
    elif r["rules"]:
        declined["rule-id-on-line"] += 1
    else:
        declined["tool-names-no-rule"] += 1
rows.sort(key=lambda row: (row[0], row[1]))

slug = re.sub(r"[^a-z0-9._-]", "-", branch.lower())
memory = memory_dir if os.path.isabs(memory_dir) else os.path.join(root, memory_dir)
target_dir = os.path.join(memory, "reviews", slug)
os.makedirs(target_dir, exist_ok=True)
ignore = os.path.join(memory, ".gitignore")
if not os.path.exists(ignore):
    with open(ignore, "w", encoding="utf-8") as handle:
        handle.write("*\n")
    print("audit-suppressions.sh: created %s holding * so the memory root stays out of git" % ignore, file=sys.stderr)

now = datetime.datetime.now(datetime.timezone.utc)
stem = os.path.join(target_dir, now.strftime("%Y%m%dT%H%M%SZ") + "-suppressions")
n = 1
while True:
    path = stem + (".md" if n == 1 else "-%d.md" % n)
    try:
        fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o644)
        break
    except FileExistsError:
        n += 1

mode = {"change": "lines added since %s" % scope["base"], "all": "the whole tree", "paths": "the named paths"}[scope["mode"]]
emitted = {row[3].split(":", 1)[0] for row in rows}
quiet = [rule for rule in (NO_REASON, NO_RULE_ID) if rule not in emitted]
out = ["---", "type: review-findings", "date: %s" % now.strftime("%Y-%m-%dT%H:%M:%SZ"), "branch: %s" % branch, "---", "",
       "## Findings", "",
       "| Rank | Tier | Confidence | Location | Surface(s) | Finding | Action |",
       "|------|------|------------|----------|------------|---------|--------|"]
for rank, row in enumerate(rows, 1):
    out.append("| %d | %s | high | %s | %s | %s | %s |" % (rank, TIER, cell(row[2]), SURFACE, cell(row[3]), cell(row[4])))
ran = "Ran: [%s (%s, %d files in scope, %d suppressions examined)]." % (SURFACE, mode, scope["files"], len(doc["suppressions"]))
if quiet:
    ran += " Returned no result: [%s]." % ", ".join(quiet)
out += ["", "## Surfaces", "", ran]
out.append("Declined candidates: %s count=%d reason=reason-on-line" % (NO_REASON, declined["reason-on-line"]))
out.append("Declined candidates: %s count=%d reason=rule-id-on-line" % (NO_RULE_ID, declined["rule-id-on-line"]))
out.append("Declined candidates: %s count=%d reason=tool-names-no-rule" % (NO_RULE_ID, declined["tool-names-no-rule"]))
if outside:
    out.append("Not examined: %d suppressions outside the repository root." % outside)
if doc.get("unread"):
    out.append("Not examined: %d files the scanner has no file kind for." % len(doc["unread"]))
with os.fdopen(fd, "w", encoding="utf-8", newline="\n") as handle:
    handle.write("\n".join(out) + "\n")
print("\nFindings file: %s" % path)
' "$WORK/report.json" "$BRANCH" "$ROOT" "$MEMORY_DIR" || exit 2
exit 0
