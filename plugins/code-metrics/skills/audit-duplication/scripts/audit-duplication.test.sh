#!/usr/bin/env bash
# test-scope: plugins/code-metrics/scripts/yaml_subset.py
# test-scope: docs/conventions/ecosystems/*.yaml # runs from the repo root, so the config resolver reads its languages
# test-scope: plugins/code-metrics/scripts/collectors/*.py plugins/code-metrics/scripts/fixtures/* docs/conventions/code-metrics.yaml
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="$SCRIPT_DIR/audit-duplication.sh"
PLUGIN_ROOT="$(cd "$SCRIPT_DIR/../../.." && pwd)"
REPO_ROOT="$SCRIPT_DIR"
while [[ -n "$REPO_ROOT" && ! -f "$REPO_ROOT/.claude-plugin/marketplace.json" ]]; do REPO_ROOT="${REPO_ROOT%/*}"; done
[[ -n "$REPO_ROOT" ]] || {
  echo 'cannot locate repo root (.claude-plugin/marketplace.json)' >&2
  exit 2
}
FIXTURES="plugins/code-metrics/scripts/fixtures"
CLUSTER="$FIXTURES/sources/cluster"
CLUSTER_REGISTRY="$FIXTURES/registry/cluster.txt"
CAPTURE="$REPO_ROOT/$FIXTURES/tool-output/jscpd.json"
REAL_REGISTRY="scripts/cross-plugin-source-registry.txt"
cd "$REPO_ROOT" || exit 2
JSCPD_ON_PATH=0
command -v jscpd >/dev/null 2>&1 && JSCPD_ON_PATH=1

FAILED=0
CASE_NUM=0
# shellcheck source=plugins/code-metrics/scripts/test-helpers.sh
source "$PLUGIN_ROOT/scripts/test-helpers.sh"

STUBS="$(mktemp -d)"
EMPTY_PATH="$(mktemp -d)"
WORK="$(mktemp -d)"
trap 'rm -rf "$STUBS" "$EMPTY_PATH" "$WORK"' EXIT
export CODE_METRICS_REPORT_DIR="$STUBS/reports"
cat >"$STUBS/jscpd" <<'STUB'
#!/usr/bin/env bash
if [[ "${1:-}" == "--version" ]]; then
  printf 'jscpd 5.2.0\n'
  exit 0
fi
[[ -z "${CM_TEST_ARGV_LOG:-}" ]] || printf '%s\n' "$*" >>"$CM_TEST_ARGV_LOG"
out=""
while [[ $# -gt 0 ]]; do
  if [[ "$1" == "--output" ]]; then
    out="$2"
    shift 2
    continue
  fi
  shift
done
mkdir -p "$out"
# The captures name files from the repository root. A run from a subdirectory
# sets CM_TEST_SUBDIR (that directory, root-relative, with a trailing slash),
# and the report names them from there, as jscpd run in that directory would.
sed "s#\"name\": \"${CM_TEST_SUBDIR:-}#\"name\": \"#" "$CM_TEST_CAPTURE" >"$out/jscpd-report.json"
exit 1
STUB
chmod +x "$STUBS/jscpd"
export CM_TEST_CAPTURE="$CAPTURE"
# shellcheck source=plugins/code-metrics/scripts/tool-free-path.sh
source "$PLUGIN_ROOT/scripts/tool-free-path.sh"
cm_assert_tool_free_path "$EMPTY_PATH"

out="$(PATH="$STUBS:$EMPTY_PATH" bash "$SCRIPT" --json --all "$CLUSTER" --registry "$CLUSTER_REGISTRY")"
assert_eq "the registry run exits 0" 0 "$?"
assert_doc "a registry-sanctioned cluster reports zero duplicated lines" "$out" \
  'd["summary"]["duplicated_lines"] == 0 and len(d["excluded"]) >= 1'
excluded_path="$(printf '%s' "$out" | "$PY" -c 'import json,sys; print(json.load(sys.stdin)["excluded"][0]["path"])' 2>/dev/null)"
assert_eq "the excluded entry names the registry line" "shared/shared-utils.sh" "$excluded_path"
excluded_registry="$(printf '%s' "$out" | "$PY" -c 'import json,sys; print(json.load(sys.stdin)["excluded"][0]["registry"])' 2>/dev/null)"
assert_contains "the excluded entry names the registry file" "$excluded_registry" "cluster.txt"
assert_doc "a total exclusion counts no file with clones while the scope counts the scanned files" "$out" \
  'd["summary"]["files"] == 0 and d["scope"]["files"] >= 2'

out="$(PATH="$STUBS:$EMPTY_PATH" bash "$SCRIPT" --json --all "$CLUSTER")"
assert_eq "the run without a registry exits 0" 0 "$?"
assert_doc "without a registry the same cluster reports duplicated lines" "$out" \
  'd["summary"]["duplicated_lines"] > 0 and d["summary"]["clone_groups"] == 1 and d["excluded"] == []'
assert_doc "a clone group replaces file and function with instances" "$out" \
  'any(r["file"] is None and r["function"] is None and len(r["instances"]) == 2 and r["values"]["tokens"] == 110 for r in d["measures"][:1])'

SUBDIR="$FIXTURES/sources"
from_sub="$(cd "$REPO_ROOT/$SUBDIR" && CM_TEST_SUBDIR="$SUBDIR/" PATH="$STUBS:$EMPTY_PATH" bash "$SCRIPT" --json --all cluster)"
assert_eq "the run from a subdirectory exits 0" 0 "$?"
same="$(printf '%s\n\x1e%s' "$out" "$from_sub" | "$PY" -c '
import json, sys
a, b = (json.loads(part) for part in sys.stdin.read().split("\x1e"))
files = lambda d: [[i["file"] for i in r["instances"]] for r in d["measures"]]
ok = (files(a) == files(b) and files(a) and a["root"] == b["root"]
      and a["scan_root"] == "." and b["scan_root"] == "'"$SUBDIR"'"
      and a["summary"] == b["summary"])
raise SystemExit(0 if ok else 1)
' && echo same)"
assert_eq "duplication from a subdirectory: same instance files, summary and root as from the root" "same" "$same"
assert_doc "the instances are named from the repository root" "$from_sub" \
  'all(i["file"].startswith("plugins/") for r in d["measures"] for i in r["instances"]) and d["root"]["kind"] == "repository"'
from_sub_excl="$(cd "$REPO_ROOT/$SUBDIR" && CM_TEST_SUBDIR="$SUBDIR/" PATH="$STUBS:$EMPTY_PATH" bash "$SCRIPT" --json --all cluster --registry "$CLUSTER_REGISTRY")"
assert_eq "the registry run from a subdirectory exits 0" 0 "$?"
assert_doc "a sanctioned cluster from a subdirectory is excluded with root-relative instances and a zero floor" "$from_sub_excl" \
  'd["summary"]["duplicated_lines"] == 0 and d["summary"]["clone_groups"] == 0 and len(d["excluded"]) >= 1 and all(i["file"].startswith("plugins/") for g in d["excluded"] for i in g["instances"]) and d["scan_root"] == "'"$SUBDIR"'"'

out="$(PATH="$STUBS:$EMPTY_PATH" bash "$SCRIPT" --all "$CLUSTER" --registry "$CLUSTER_REGISTRY")"
assert_eq "the markdown run exits 0" 0 "$?"
assert_contains "markdown carries the run table" "$out" "## Coverage of this run"
assert_contains "markdown states the duplicated-line count" "$out" "Duplicated lines"
assert_contains "markdown states the exclusion" "$out" "Excluded by a sanctioned-replication registry"
assert_contains "markdown counts no file with clones after a total exclusion" "$out" "Files with clones: 0."
assert_contains "markdown says which files the summary leaves out, and why" "$out" \
  "so the 2 file(s) holding nothing but excluded groups are left out of it (summary.files_excluded_only)"

out="$(PATH="$EMPTY_PATH" bash "$SCRIPT" --json --all "$CLUSTER")"
assert_eq "an all-collectors-absent run exits 0" 0 "$?"
assert_doc "an all-collectors-absent run is status empty with the language unavailable" "$out" \
  'd["status"] == "empty" and d["unavailable"] == ["bash/duplication"]'
assert_contains "the unavailable row carries the install hint" "$out" "npm install -g jscpd"

PATH="$STUBS:$EMPTY_PATH" bash "$SCRIPT" --json --all "$CLUSTER" --registry /nonexistent-registry.txt >/dev/null 2>&1
assert_eq "a missing --registry exits 2" 2 "$?"

printf '%s\n' '{"duplication":{"rollup_depth":"two"}}' >"$WORK/bad-depth.json"
err="$(PATH="$STUBS:$EMPTY_PATH" bash "$SCRIPT" --config "$WORK/bad-depth.json" --json --all "$CLUSTER" 2>&1 >/dev/null)"
assert_eq "a non-integer rollup_depth exits 2" 2 "$?"
assert_contains "the refusal names the key" "$err" "duplication.rollup_depth"
assert_contains "the refusal names the value" "$err" "two"
printf '%s\n' '{"duplication":{"rollup_depth":2.0}}' >"$WORK/float-depth.json"
err="$(PATH="$STUBS:$EMPTY_PATH" bash "$SCRIPT" --config "$WORK/float-depth.json" --json --all "$CLUSTER" 2>&1 >/dev/null)"
assert_eq "a float rollup_depth exits 2" 2 "$?"
assert_contains "a float is named in the refusal" "$err" "2.0"
printf '%s\n' '{"duplication":{"rollup_depth":"2"}}' >"$WORK/quoted-depth.json"
err="$(PATH="$STUBS:$EMPTY_PATH" bash "$SCRIPT" --config "$WORK/quoted-depth.json" --json --all "$CLUSTER" 2>&1 >/dev/null)"
assert_eq "a quoted rollup_depth exits 2" 2 "$?"
assert_contains "a quoted integer is named in the refusal" "$err" "'2'"

"$PY" "$PLUGIN_ROOT/scripts/resolve-config.py" --ladder "$PLUGIN_ROOT/scripts/collector-ladder.tsv" --home "$WORK" >"$WORK/base.json" 2>/dev/null
"$PY" -c 'import json,sys; d=json.load(open(sys.argv[1])); d["duplication"]["min_tokens"] = 77; d["duplication"]["min_lines"] = 9; d["duplication"]["ignore"] = ["**/vendor/**"]; d["duplication"]["max_size"] = "8kb"; d["duplication"]["max_lines"] = 0; print(json.dumps(d))' "$WORK/base.json" >"$WORK/tuned.json"
CM_TEST_ARGV_LOG="$WORK/argv.log" PATH="$STUBS:$EMPTY_PATH" bash "$SCRIPT" --json --all "$CLUSTER" --config "$WORK/tuned.json" >/dev/null 2>&1
assert_eq "the tuned run exits 0" 0 "$?"
argv="$(cat "$WORK/argv.log" 2>/dev/null)"
assert_contains "min_tokens reaches the collector" "$argv" "--min-tokens 77"
assert_contains "min_lines reaches the collector" "$argv" "--min-lines 9"
assert_contains "the ignore globs reach the collector" "$argv" "--ignore **/vendor/**"
assert_contains "max_size reaches the collector one byte above the bound" "$argv" "--max-size 8193"
assert_contains "a max_lines of 0 means no cap and reaches the collector as the explicit large value" "$argv" "--max-lines 2147483647"

ALIGNED="$FIXTURES/clone-classes/aligned"
out="$(CM_TEST_CAPTURE="$REPO_ROOT/$FIXTURES/tool-output/jscpd-aligned3.json" PATH="$STUBS:$EMPTY_PATH" bash "$SCRIPT" --json --all "$ALIGNED")"
assert_eq "the aligned three-copy run exits 0" 0 "$?"
assert_doc "three aligned copies are one clone class with the lines counted once" "$out" \
  'd["summary"]["clone_groups"] == 1 and d["summary"]["duplicated_lines"] == 41 and len(d["measures"][0]["instances"]) == 3 and "clustered" in d["measures"][0]["labels"]'

OFFSET="$FIXTURES/clone-classes/offset"
out="$(CM_TEST_CAPTURE="$REPO_ROOT/$FIXTURES/tool-output/jscpd-offset3.json" PATH="$STUBS:$EMPTY_PATH" bash "$SCRIPT" --json --all "$OFFSET")"
assert_eq "the offset three-copy run exits 0" 0 "$?"
assert_doc "a partial third copy stays a second clone group" "$out" \
  'd["summary"]["clone_groups"] == 2 and d["summary"]["duplicated_lines"] == 58 and all(len(r["instances"]) == 2 and "clustered" not in r["labels"] for r in d["measures"])'

grep -q 'audit-duplication.sh \[--json\]' < <(bash "$SCRIPT" --help 2>&1)
assert_eq "--help prints usage" 0 "$?"

detects_clones() {
  local probe="$WORK/probe"
  mkdir -p "$probe/one" "$probe/two" "$probe/out" || return 1
  cp "$CLUSTER/alpha/shared/shared-utils.sh" "$probe/one/probe-utils.sh" || return 1
  cp "$CLUSTER/alpha/shared/shared-utils.sh" "$probe/two/probe-utils.sh" || return 1
  jscpd --reporters json --output "$probe/out" --absolute --silent \
    "$probe/one/probe-utils.sh" "$probe/two/probe-utils.sh" >/dev/null 2>&1
  grep -q 'probe-utils.sh' "$probe/out/jscpd-report.json" 2>/dev/null
}
if [[ $JSCPD_ON_PATH -eq 1 ]] && ! detects_clones; then
  printf 'SKIP jscpd (on PATH but not a working detector): real hook-*.sh cluster case\n'
  JSCPD_ON_PATH=0
fi
if [[ $JSCPD_ON_PATH -eq 1 ]]; then
  hook_modules=(
    hook-bash-parse.sh hook-git-parse.sh hook-shell-words.sh hook-enabled.sh
    hook-file-path.sh hook-git.sh hook-json.sh hook-output.sh
    hook-path.sh hook-stdin.sh hook-telemetry.sh
  )
  for mod in "${hook_modules[@]}"; do
    hook_copies=()
    for p in plugins/*/hooks/"$mod" plugins/repo-hygiene/skills/clean/scripts/"$mod"; do
      [[ -f "$p" ]] && hook_copies+=("$p")
    done
    out="$(bash "$SCRIPT" --json --registry "$REAL_REGISTRY" "${hook_copies[@]}")"
    assert_eq "the real $mod cluster run exits 0" 0 "$?"
    assert_doc "the real $mod cluster reports zero cross-copy debt through the registry" "$out" \
      'all(len({i["file"] for i in m["instances"]}) == 1 for m in d["measures"]) and any(e["path"] == ("hooks/" + "'"$mod"'") or ("/'"$mod"' ") in e["path"] for e in d["excluded"])'
  done
else
  printf 'SKIP jscpd (not on PATH): real hook-*.sh cluster case\n'
fi

TREND_DIR="$WORK/trend-reports"
mkdir -p "$TREND_DIR"
out="$(CODE_METRICS_REPORT_DIR="$TREND_DIR" PATH="$STUBS:$EMPTY_PATH" bash "$SCRIPT" --all "$CLUSTER" --registry "$CLUSTER_REGISTRY")"
assert_eq "the first persisted run exits 0" 0 "$?"
case "$out" in
  *"Clone trend"*) fail "with no earlier document no trend line is printed" "no Clone trend line" "$out" ;;
  *) pass "with no earlier document no trend line is printed" ;;
esac
json="$(CODE_METRICS_REPORT_DIR="$TREND_DIR" PATH="$STUBS:$EMPTY_PATH" bash "$SCRIPT" --json --all "$CLUSTER")"
assert_eq "the JSON run after one persisted document exits 0" 0 "$?"
assert_doc "the JSON document carries the trend against the earlier document" "$json" \
  'd["trend"]["clone_groups"] == 1 and d["trend"]["previous_clone_groups"] == 0 and d["trend"]["delta"] == 1 and d["trend"]["previous_document"].endswith(".json")'
printf '%s\n' '{"schema":"code-metrics/v3","skill":"audit-duplication","status":"complete","generated_at":"2999-01-01T00:00:00Z","scope":{"mode":"change"},"summary":{"duplicated_lines":90,"clone_groups":7}}' \
  >"$TREND_DIR/audit-duplication-29990101T000000Z.json"
printf '%s\n' '{"schema":"code-metrics/v3","skill":"audit-duplication","status":"empty","generated_at":"2999-01-01T00:00:01Z","scope":{"mode":"all"},"summary":{"files":0}}' \
  >"$TREND_DIR/audit-duplication-29990101T000001Z.json"
out="$(CODE_METRICS_REPORT_DIR="$TREND_DIR" PATH="$STUBS:$EMPTY_PATH" bash "$SCRIPT" --all "$CLUSTER")"
assert_eq "the second persisted run exits 0" 0 "$?"
assert_contains "the trend line prints this run's count, the previous count and the delta" "$out" \
  "Clone trend: 1 clone class(es) now, 0 in the previous run"
assert_contains "the trend line ends with the signed delta" "$out" "delta +1;"
out="$(CODE_METRICS_REPORT_DIR="$TREND_DIR" PATH="$STUBS:$EMPTY_PATH" bash "$SCRIPT" --all "$CLUSTER" --registry "$CLUSTER_REGISTRY")"
assert_contains "a shrinking count prints a negative delta against the newest earlier run" "$out" \
  "Clone trend: 0 clone class(es) now, 1 in the previous run"
assert_contains "the negative delta is signed" "$out" "delta -1;"

ALPHA="$CLUSTER/alpha/shared/shared-utils.sh"
trend_dir() {
  local dir="$WORK/trend-$1"
  mkdir -p "$dir"
  printf '%s\n' '{"schema":"code-metrics/v3","skill":"audit-duplication","status":"complete","generated_at":"2026-10-01T08:00:00Z","scope":{"mode":"all"},"summary":{"duplicated_lines":30,"clone_groups":3},"measures":[]}' \
    >"$dir/audit-duplication-20261001T080000Z.json"
  printf '%s\n' "$dir"
}
TIMEOUT=()
command -v timeout >/dev/null 2>&1 && TIMEOUT=(timeout 60)
trend_run() {
  CODE_METRICS_REPORT_DIR="$1" PATH="$STUBS:$EMPTY_PATH" ${TIMEOUT[@]+"${TIMEOUT[@]}"} bash "$SCRIPT" "${@:2}" --all "$CLUSTER"
}

dir="$(trend_dir forged)"
printf '%s\n' '{"schema":"code-metrics/v3","skill":"audit-duplication","status":"complete","generated_at":"2026-10-02T08:00:00Z\nForged line","scope":{"mode":"all"},"summary":{"duplicated_lines":90,"clone_groups":9},"measures":[]}' \
  >"$dir/audit-duplication-20261002T080000Z.json"
out="$(trend_run "$dir")"
assert_contains "a multi-line generated_at is passed over for the older report" "$out" \
  "Clone trend: 1 clone class(es) now, 3 in the previous run (2026-10-01T08:00:00Z)"
case "$out" in
  *"Forged line"*) fail "a forged generated_at never reaches the report" "no Forged line" "$out" ;;
  *) pass "a forged generated_at never reaches the report" ;;
esac

dir="$(trend_dir negative)"
printf '%s\n' '{"schema":"code-metrics/v3","skill":"audit-duplication","status":"complete","generated_at":"2026-10-02T08:00:00Z","scope":{"mode":"all"},"summary":{"duplicated_lines":10,"clone_groups":-4},"measures":[]}' \
  >"$dir/audit-duplication-20261002T080000Z.json"
json="$(trend_run "$dir" --json)"
assert_doc "a negative clone_groups is passed over for the older report" "$json" \
  'd["trend"]["previous_clone_groups"] == 3 and d["trend"]["delta"] == -2'

dir="$(trend_dir fifo)"
if mkfifo "$dir/audit-duplication-20261002T080000Z.json" 2>/dev/null && [[ -p "$dir/audit-duplication-20261002T080000Z.json" ]]; then
  json="$(trend_run "$dir" --json)"
  assert_eq "a FIFO named like a report does not hang the run" 0 "$?"
  assert_doc "a FIFO named like a report is passed over for the older report" "$json" \
    'd["trend"]["previous_clone_groups"] == 3'
else
  printf 'SKIP mkfifo (no FIFO support here): FIFO report case\n'
fi

dir="$(trend_dir wrong-types)"
printf '%s\n' '{"schema":"code-metrics/v3","skill":"audit-duplication","status":"complete","generated_at":"2026-10-02T08:00:00Z","scope":"all","summary":{"duplicated_lines":10,"clone_groups":5},"measures":[]}' \
  >"$dir/audit-duplication-20261002T080000Z.json"
printf '%s\n' '{"schema":"code-metrics/v3","skill":"audit-duplication","status":"complete","generated_at":"2026-10-03T08:00:00Z","scope":{"mode":"all"},"summary":[1, 2],"measures":[]}' \
  >"$dir/audit-duplication-20261003T080000Z.json"
printf '%s\n' '[1, 2, 3]' >"$dir/audit-duplication-20261004T080000Z.json"
json="$(trend_run "$dir" --json)"
assert_doc "a wrong-typed scope, summary or document falls through to the older valid report" "$json" \
  'd["trend"]["previous_clone_groups"] == 3'

dir="$(trend_dir oversized)"
{
  printf '%s' '{"schema":"code-metrics/v3","skill":"audit-duplication","status":"complete","generated_at":"2026-10-02T08:00:00Z","scope":{"mode":"all"},"summary":{"duplicated_lines":80,"clone_groups":8},"measures":[]}'
  head -c 6000000 /dev/zero | tr '\0' ' '
} >"$dir/audit-duplication-20261002T080000Z.json"
json="$(trend_run "$dir" --json)"
assert_doc "a report over the size cap is passed over for the older report" "$json" \
  'd["trend"]["previous_clone_groups"] == 3'

dir="$(trend_dir other-schema)"
printf '%s\n' '{"schema":"code-metrics/v1","skill":"audit-duplication","status":"complete","generated_at":"2026-10-02T08:00:00Z","scope":{"mode":"all"},"summary":{"duplicated_lines":70,"clone_groups":7},"measures":[]}' \
  >"$dir/audit-duplication-20261002T080000Z.json"
json="$(trend_run "$dir" --json)"
assert_doc "a report with another schema identifier is passed over for the older report" "$json" \
  'd["trend"]["previous_clone_groups"] == 3'

dir="$(trend_dir huge-count)"
printf '%s\n' '{"schema":"code-metrics/v3","skill":"audit-duplication","status":"complete","generated_at":"2026-10-02T08:00:00Z","scope":{"mode":"all"},"summary":{"duplicated_lines":70,"clone_groups":1000000000001},"measures":[]}' \
  >"$dir/audit-duplication-20261002T080000Z.json"
out="$(trend_run "$dir")"
assert_contains "a count above the cap is passed over for the older report" "$out" \
  "Clone trend: 1 clone class(es) now, 3 in the previous run"
case "$out" in
  *1000000000001*) fail "a count above the cap never reaches the report" "no 1000000000001" "$out" ;;
  *) pass "a count above the cap never reaches the report" ;;
esac

dir="$(trend_dir grown)"
printf '%s\n' '{"schema":"code-metrics/v3","skill":"audit-duplication","status":"complete","generated_at":"2026-10-02T08:00:00Z","scope":{"mode":"all"},"summary":{"duplicated_lines":41,"clone_groups":1},"measures":[{"instances":[{"file":"'"$ALPHA"'","start_line":1,"end_line":41}],"values":{"lines":41}}]}' \
  >"$dir/audit-duplication-20261002T080000Z.json"
json="$(trend_run "$dir" --json)"
assert_doc "a class with more copies than its earlier counterpart is listed as grown" "$json" \
  'd["trend"]["new_classes"] == [] and d["trend"]["grown_classes"] == [{"file": "'"$ALPHA"'", "start_line": 1, "copies": 2, "previous_copies": 1, "lines": 41}]'
dir="$(trend_dir new)"
json="$(trend_run "$dir" --json)"
assert_doc "a class with no earlier counterpart is listed as new" "$json" \
  'd["trend"]["grown_classes"] == [] and d["trend"]["new_classes"] == [{"file": "'"$ALPHA"'", "start_line": 1, "copies": 2, "lines": 41}]'

dir="$(trend_dir keep)"
json="$(trend_run "$dir" --json --keep)"
assert_doc "--json --keep prints the document alone" "$json" 'd["summary"]["clone_groups"] == 1'
json="$(trend_run "$dir" --json)"
assert_doc "the next run compares against the document --keep kept" "$json" \
  'd["trend"]["previous_clone_groups"] == 1 and d["trend"]["delta"] == 0 and d["trend"]["new_classes"] == [] and d["trend"]["grown_classes"] == []'
kept="$(find "$dir" -name 'audit-duplication-*.json' | wc -l)"
assert_eq "--keep kept one document beside the baseline and --json alone kept none" 2 "$((kept))"

printf '%d cases, %d failed\n' "$CASE_NUM" "$FAILED"
exit $((FAILED > 0 ? 1 : 0))
