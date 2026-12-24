#!/usr/bin/env bash
# test-scope: plugins/code-metrics/scripts/collectors/*.py plugins/code-metrics/scripts/fixtures/* plugins/code-metrics/scripts/yaml_subset.py plugins/code-metrics/scripts/entity_free_xml.py
# test-scope: docs/conventions/ecosystems/*.yaml docs/conventions/code-metrics.yaml scripts/cross-plugin-source-registry.txt # runs from the repo root, so the config resolver reads its languages
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="$SCRIPT_DIR/audit-complexity.sh"
REPO_ROOT="$SCRIPT_DIR"
while [[ -n "$REPO_ROOT" && ! -f "$REPO_ROOT/.claude-plugin/marketplace.json" ]]; do REPO_ROOT="${REPO_ROOT%/*}"; done
REPO_ROOT="${REPO_ROOT%/.dist/test-root}"
[[ -n "$REPO_ROOT" ]] || {
  echo 'cannot locate repo root (.claude-plugin/marketplace.json)' >&2
  exit 2
}
PLUGIN_ROOT="$(cd "$SCRIPT_DIR/../../.." && pwd)"
SOURCES="plugins/code-metrics/scripts/fixtures/sources"
CAPTURES="$PLUGIN_ROOT/scripts/fixtures/tool-output"
cd "$REPO_ROOT" || exit 2

FAILED=0
CASE_NUM=0
# shellcheck source=plugins/code-metrics/scripts/test-helpers.sh
source "$PLUGIN_ROOT/scripts/test-helpers.sh"

STUBS="$(mktemp -d)" || exit 2
EMPTY_PATH="$(mktemp -d)" || exit 2
trap 'rm -rf "$STUBS" "$EMPTY_PATH"' EXIT
export CODE_METRICS_REPORT_DIR="$STUBS/reports"

cat >"$STUBS/lizard" <<EOF
#!/usr/bin/env bash
if [[ "\${1:-}" == "--version" ]]; then printf '1.24.0\n'; exit 0; fi
cat "$CAPTURES/lizard.csv"
EOF
cat >"$STUBS/radon" <<EOF
#!/usr/bin/env bash
if [[ "\${1:-}" == "--version" ]]; then printf '6.0.1\n'; exit 0; fi
if [[ "\${1:-}" == "cc" ]]; then cat "$CAPTURES/radon-cc.json"; exit 0; fi
if [[ "\${1:-}" == "hal" ]]; then cat "$CAPTURES/radon-hal.json"; exit 0; fi
exit 0
EOF
cat >"$STUBS/multimetric" <<EOF
#!/usr/bin/env bash
if [[ "\${1:-}" == "--version" ]]; then printf '2.4.4\n'; exit 0; fi
cat "$CAPTURES/multimetric.json"
EOF
cat >"$STUBS/gocognit" <<EOF
#!/usr/bin/env bash
case "\${1:-}" in -version | --version) printf 'v1.2.1\n'; exit 0 ;; esac
cat "$CAPTURES/gocognit.json"
EOF
cat >"$STUBS/shellmetrics" <<EOF
#!/usr/bin/env bash
if [[ "\${1:-}" == "--version" ]]; then printf '0.5.0\n'; exit 0; fi
cat "$CAPTURES/shellmetrics.csv"
EOF
chmod +x "$STUBS"/*

# shellcheck source=plugins/code-metrics/scripts/tool-free-path.sh
source "$PLUGIN_ROOT/scripts/tool-free-path.sh"
cm_assert_tool_free_path "$EMPTY_PATH"
unset CODE_METRICS_DISABLE_BUNDLED

out="$(PATH="$STUBS:$EMPTY_PATH" bash "$SCRIPT" --json --all "$SOURCES")"
rc=$?
assert_eq "--json exits 0" 0 "$rc"
assert_doc "--json prints a code-metrics/v3 document for audit-complexity" "$out" \
  'd["schema"]=="code-metrics/v3" and d["skill"]=="audit-complexity" and d["run"]'
assert_doc "cyclomatic cites ISO/IEC 5055 8.2.117 at a reference of 20" "$out" \
  'any(t["measure"]=="cyclomatic" and t["reference"]==20 and "8.2.117" in t["provenance"] for t in d["thresholds"])'
assert_doc "cognitive and halstead_difficulty have no reference" "$out" \
  'all(t["reference"] is None for t in d["thresholds"] if t["measure"] in ("cognitive","halstead_difficulty")) and len([t for t in d["thresholds"] if t["measure"] in ("cognitive","halstead_difficulty")])==2'
assert_doc "python cognitive is unavailable, not silent" "$out" \
  'any(r["language"]=="python" and r["measure"]=="cognitive" and r["status"]=="unavailable" and r["reason"] for r in d["run"])'
assert_doc "bash cognitive is unavailable, not silent" "$out" \
  'any(r["language"]=="bash" and r["measure"]=="cognitive" and r["status"]=="unavailable" and r["reason"] for r in d["run"])'
assert_doc "the python fixture carries function ranges for the CRAP join" "$out" \
  'any(r["file"].endswith("cm_sample.py") and r["start_line"]==9 and r["end_line"]==20 for r in d["measures"])'
assert_doc "the go language reports cognitive complexity from gocognit" "$out" \
  'any(r["language"]=="go" and r["values"].get("cognitive")==2 for r in d["measures"])'
assert_doc "the bash language reports cyclomatic complexity from shellmetrics" "$out" \
  'any(r["language"]=="bash" and r["values"].get("cyclomatic")==3 for r in d["measures"])'
assert_doc "halstead difficulty is reported and never fabricated as zero" "$out" \
  'all(r["values"]["halstead_difficulty"] for r in d["measures"] if "halstead_difficulty" in r["values"])'
assert_doc "the four measurable fixtures are measured and CmSample.cs is deferred" "$out" \
  'sorted({r["file"].rsplit("/",1)[1] for r in d["measures"]})==["cm-sample.go","cm-sample.sh","cm-sample.ts","cm_sample.py"] and any(r["language"]=="dotnet" and r["status"]=="deferred" for r in d["run"])'

out="$(PATH="$STUBS:$EMPTY_PATH" bash "$SCRIPT" --all "$SOURCES")"
rc=$?
assert_eq "markdown exits 0" 0 "$rc"
assert_contains "markdown carries the run table" "$out" "Coverage of this run"
assert_contains "markdown carries the cited cyclomatic reference" "$out" "8.2.117"
assert_contains "markdown states that a reference is not a bar" "$out" "never a bar"
assert_contains "markdown carries the Labels column" "$out" "| File | Function | Language | Labels |"
assert_contains "markdown names the persisted document" "$out" "Full document: $CODE_METRICS_REPORT_DIR/audit-complexity-"
doc_path="$(printf '%s\n' "$out" | sed -n 's/^Full document: //p')"
"$PY" -c 'import json,sys; d=json.load(open(sys.argv[1])); raise SystemExit(0 if d["schema"]=="code-metrics/v3" and d["skill"]=="audit-complexity" else 1)' "$doc_path"
assert_eq "the persisted document is the code-metrics/v3 JSON the markdown was rendered from" 0 "$?"
out="$(PATH="$STUBS:$EMPTY_PATH" CODE_METRICS_REPORT_DIR=/proc/code-metrics-cannot-write bash "$SCRIPT" --all "$SOURCES" 2>"$STUBS/err.txt")"
rc=$?
err="$(cat "$STUBS/err.txt")"
assert_eq "an unwritable report directory does not fail the run" 0 "$rc"
assert_contains "an unwritable report directory is named on stderr with the --json remedy" "$err" "not writable"
case "$out" in
  *"Full document:"*) fail "no document line when nothing was persisted" "no Full document line" "$(printf '%s' "$out" | tail -3)" ;;
  *) pass "no document line when nothing was persisted" ;;
esac

out="$(PATH="$EMPTY_PATH" bash "$SCRIPT" --json --all "$SOURCES")"
rc=$?
assert_eq "exit 0 when no collector resolved" 0 "$rc"
assert_doc "status empty and every run row non-ok with a reason" "$out" \
  'd["status"]=="empty" and d["run"] and all(r["status"]!="ok" and r["reason"] for r in d["run"]) and d["measures"]==[]'
out="$(PATH="$EMPTY_PATH" bash "$SCRIPT" --all "$SOURCES")"
assert_contains "the all-unavailable run renders the Measured nothing headline" "$out" "Measured nothing"

PATH="$EMPTY_PATH" bash "$SCRIPT" "$SOURCES/does-not-exist.py" >/dev/null 2>&1
assert_eq "a missing explicit path exits 2" 2 "$?"
grep -q 'audit-complexity.sh \[--json\]' < <(PATH="$EMPTY_PATH" bash "$SCRIPT" --help 2>&1)
assert_eq "--help prints usage" 0 "$?"

printf '%d cases, %d failed\n' "$CASE_NUM" "$FAILED"
exit $((FAILED > 0 ? 1 : 0))
