#!/usr/bin/env bash
# test-scope: scripts/selection-audit-ci.sh scripts/selection-audit-rollup.sh
set -uo pipefail
unset RUNNER_TEMP

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CI_SCRIPT="$SELF_DIR/selection-audit-ci.sh"
ROLLUP_SCRIPT="$SELF_DIR/selection-audit-rollup.sh"
# shellcheck source=lib/test-harness.sh
. "$SELF_DIR/lib/test-harness.sh"

TMP_ROOT="$(mktemp -d)"
trap 'rm -rf "$TMP_ROOT"' EXIT

cat >"$TMP_ROOT/stub-audit.sh" <<'EOF'
#!/usr/bin/env bash
out=""
while (($# > 0)); do
  case "$1" in
    --out) out="$2" && shift 2 ;;
    *) shift ;;
  esac
done
mkdir -p "$out"
case "${STUB_MODE:-clean}" in
  clean)
    : >"$out/gaps.tsv"
    exit 0
    ;;
  gaps)
    printf 'suites/a.test.sh\tdata/x.json\tselects 3 other suite(s)\n' >"$out/gaps.tsv"
    printf 'suites/a.test.sh\tdata/y.json\tselects no suite\n' >>"$out/gaps.tsv"
    exit 1
    ;;
  error)
    : >"$out/gaps.tsv"
    exit 2
    ;;
esac
EOF
chmod +x "$TMP_ROOT/stub-audit.sh"

out="$(RUNNER_TEMP="$TMP_ROOT/ci-clean" GITHUB_OUTPUT="$TMP_ROOT/out-clean" \
  GITHUB_REPOSITORY="o/r" GITHUB_RUN_ID="101" SHARD_INPUT="1/7" \
  SELECTION_AUDIT_BIN="$TMP_ROOT/stub-audit.sh" STUB_MODE=clean \
  bash "$CI_SCRIPT" 2>&1)"
rc=$?
if [[ "$rc" -eq 0 ]] && grep -qx 'outcome=clean' "$TMP_ROOT/out-clean" &&
  grep -qx 'gaps-count=0' "$TMP_ROOT/out-clean" && grep -qx 'explicit-suites=false' "$TMP_ROOT/out-clean" &&
  [[ "$(jq -r '.shard' "$TMP_ROOT/ci-clean/selection-audit/meta.json")" == "1/7" ]]; then
  ok "ci: clean run exits 0 and writes meta.json + outputs"
else
  fail "ci clean: rc=$rc out=$out outputs=$(cat "$TMP_ROOT/out-clean" 2>/dev/null)"
fi

out="$(RUNNER_TEMP="$TMP_ROOT/ci-gaps" GITHUB_OUTPUT="$TMP_ROOT/out-gaps" \
  GITHUB_REPOSITORY="o/r" GITHUB_RUN_ID="102" SHARD_INPUT="2/7" \
  SELECTION_AUDIT_BIN="$TMP_ROOT/stub-audit.sh" STUB_MODE=gaps \
  bash "$CI_SCRIPT" 2>&1)"
rc=$?
if [[ "$rc" -eq 0 ]] && grep -qx 'outcome=gaps' "$TMP_ROOT/out-gaps" &&
  grep -qx 'gaps-count=2' "$TMP_ROOT/out-gaps" &&
  [[ "$out" == *"::warning file=suites/a.test.sh,title=Test-selection gap::suites/a.test.sh reads 2 file(s)"* ]]; then
  ok "ci: gaps-only run exits 0 with warning annotation and gaps-count=2"
else
  fail "ci gaps: rc=$rc out=$out outputs=$(cat "$TMP_ROOT/out-gaps" 2>/dev/null)"
fi

out="$(RUNNER_TEMP="$TMP_ROOT/ci-err" GITHUB_OUTPUT="$TMP_ROOT/out-err" \
  GITHUB_REPOSITORY="o/r" GITHUB_RUN_ID="103" SHARD_INPUT="3/7" \
  SELECTION_AUDIT_BIN="$TMP_ROOT/stub-audit.sh" STUB_MODE=error \
  bash "$CI_SCRIPT" 2>&1)"
rc=$?
if [[ "$rc" -eq 2 ]] && grep -qx 'outcome=error' "$TMP_ROOT/out-err" &&
  [[ "$out" == *"::error title=Selection audit trace error::"* ]]; then
  ok "ci: trace error exits 2 with error annotation"
else
  fail "ci error: rc=$rc out=$out"
fi

out="$(RUNNER_TEMP="$TMP_ROOT/ci-explicit" GITHUB_OUTPUT="$TMP_ROOT/out-explicit" \
  SUITES_INPUT="suites/a.test.sh" SELECTION_AUDIT_BIN="$TMP_ROOT/stub-audit.sh" STUB_MODE=clean \
  bash "$CI_SCRIPT" 2>&1)"
rc=$?
if [[ "$rc" -eq 0 ]] && grep -qx 'explicit-suites=true' "$TMP_ROOT/out-explicit" &&
  grep -qx 'shard=0/1' "$TMP_ROOT/out-explicit"; then
  ok "ci: explicit SUITES_INPUT sets explicit-suites=true and shard=0/1"
else
  fail "ci explicit: rc=$rc outputs=$(cat "$TMP_ROOT/out-explicit" 2>/dev/null)"
fi

mkdir -p "$TMP_ROOT/bin"
cat >"$TMP_ROOT/bin/gh" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
state_dir="${STUB_GH_DIR:?}"
log_file="$state_dir/calls.log"
printf '%s\n' "$*" >>"$log_file"

method="GET"
path=""
body=""
state_arg=""
state_reason=""
jq_expr=""
while (($# > 0)); do
  case "$1" in
    api) shift ;;
    --paginate) shift ;;
    -X) method="$2" && shift 2 ;;
    -H) shift 2 ;;
    --input) cat >/dev/null && shift 2 ;;
    --jq) jq_expr="$2" && shift 2 ;;
    -f)
      kv="$2"
      shift 2
      case "$kv" in
        body=*) body="${kv#body=}" ;;
        state=*) state_arg="${kv#state=}" ;;
        state_reason=*) state_reason="${kv#state_reason=}" ;;
      esac
      ;;
    *)
      [[ -z "$path" ]] && path="$1"
      shift
      ;;
  esac
done

case "$method:$path" in
  GET:repos/*/issues\?*)
    if [[ -f "$state_dir/issue.json" ]]; then
      resp="$(jq -s '.' "$state_dir/issue.json")"
    else
      resp="[]"
    fi
    if [[ -n "$jq_expr" ]]; then
      jq -r "$jq_expr" <<<"$resp"
    else
      printf '%s\n' "$resp"
    fi
    ;;
  GET:repos/*/issues/[0-9]*)
    if [[ -n "$jq_expr" ]]; then
      jq -r "$jq_expr" "$state_dir/issue.json"
    else
      cat "$state_dir/issue.json"
    fi
    ;;
  POST:repos/*/issues)
    jq -n --arg body "$body" '{number: 99, state: "open", state_reason: null, pull_request: null, body: $body}' >"$state_dir/issue.json"
    if [[ -n "$jq_expr" ]]; then
      jq -r "$jq_expr" "$state_dir/issue.json"
    else
      cat "$state_dir/issue.json"
    fi
    ;;
  POST:repos/*/issues/*/issue-field-values)
    echo '[{"issue_field_id":48484079}]'
    ;;
  POST:repos/*/issues/*/comments)
    printf '%s\n' "$body" >"$state_dir/last-comment.txt"
    echo '{}'
    ;;
  PATCH:repos/*/issues/*)
    jq \
      --arg body "$body" \
      --arg st "$state_arg" \
      --arg sr "$state_reason" '
      (if $body != "" then .body = $body else . end)
      | (if $st != "" then .state = $st else . end)
      | (if $sr != "" then .state_reason = $sr else . end)
    ' "$state_dir/issue.json" >"$state_dir/issue.json.tmp"
    mv "$state_dir/issue.json.tmp" "$state_dir/issue.json"
    cat "$state_dir/issue.json"
    ;;
  *)
    echo "unexpected gh call: $method $path" >&2
    exit 1
    ;;
esac
EOF
chmod +x "$TMP_ROOT/bin/gh"

GH_STATE="$TMP_ROOT/gh-state"
mkdir -p "$GH_STATE" "$TMP_ROOT/d1" "$TMP_ROOT/d2" "$TMP_ROOT/d3" "$TMP_ROOT/d4" "$TMP_ROOT/d5"

jq -n '{shard:"1/7",commit:"aaaa11111",run_url:"https://github.com/o/r/actions/runs/1",outcome:"gaps",gaps_count:1,explicit_suites:false}' >"$TMP_ROOT/d1/meta.json"
printf 'suites/s1.test.sh\tfiles/f1.json\tselects 2 other suite(s)\n' >"$TMP_ROOT/d1/gaps.tsv"

out="$(PATH="$TMP_ROOT/bin:$PATH" STUB_GH_DIR="$GH_STATE" GITHUB_REPOSITORY="o/r" \
  GITHUB_STEP_SUMMARY="$TMP_ROOT/rollup-sum.md" bash "$ROLLUP_SCRIPT" "$TMP_ROOT/d1" 2>&1)"
rc=$?
body1="$(jq -r '.body' "$GH_STATE/issue.json")"
if [[ "$rc" -eq 0 && "$out" == *"Opened selection-audit rollup #99 (1 gap(s) across 1 shard(s))"* ]] &&
  grep -q 'issue-field-values' "$GH_STATE/calls.log" &&
  [[ "$body1" == *"Shard \`1/7\`"* ]]; then
  ok "rollup: opens Task issue with Work status needs-triage on first gap"
else
  fail "rollup open: rc=$rc out=$out"
fi

jq -n '{shard:"2/7",commit:"bbbb22222",run_url:"https://github.com/o/r/actions/runs/2",outcome:"gaps",gaps_count:1,explicit_suites:false}' >"$TMP_ROOT/d2/meta.json"
printf 'suites/s2.test.sh\tfiles/f2.json\tselects no suite\n' >"$TMP_ROOT/d2/gaps.tsv"

out="$(PATH="$TMP_ROOT/bin:$PATH" STUB_GH_DIR="$GH_STATE" GITHUB_REPOSITORY="o/r" \
  bash "$ROLLUP_SCRIPT" "$TMP_ROOT/d2" 2>&1)"
rc=$?
body2="$(jq -r '.body' "$GH_STATE/issue.json")"
if [[ "$rc" -eq 0 && "$out" == *"Updated selection-audit rollup #99 (2 gap(s) across 2 shard(s))"* ]] &&
  [[ "$body2" == *"Shard \`1/7\`"* && "$body2" == *"Shard \`2/7\`"* ]]; then
  ok "rollup: second shard merges alongside first shard without clobbering it"
else
  fail "rollup merge: rc=$rc out=$out"
fi

jq -n '{shard:"1/7",commit:"cccc33333",run_url:"https://github.com/o/r/actions/runs/3",outcome:"clean",gaps_count:0,explicit_suites:false}' >"$TMP_ROOT/d3/meta.json"
: >"$TMP_ROOT/d3/gaps.tsv"

out="$(PATH="$TMP_ROOT/bin:$PATH" STUB_GH_DIR="$GH_STATE" GITHUB_REPOSITORY="o/r" \
  bash "$ROLLUP_SCRIPT" "$TMP_ROOT/d3" 2>&1)"
rc=$?
body3="$(jq -r '.body' "$GH_STATE/issue.json")"
if [[ "$rc" -eq 0 && "$(jq -r '.state' "$GH_STATE/issue.json")" == "open" ]] &&
  [[ "$body3" != *"Shard \`1/7\`"* && "$body3" == *"Shard \`2/7\`"* ]]; then
  ok "rollup: clean shard removes only its own gaps while keeping other shards open"
else
  fail "rollup partial clear: rc=$rc out=$out state=$(jq -r '.state' "$GH_STATE/issue.json")"
fi

jq -n '{shard:"2/7",commit:"dddd44444",run_url:"https://github.com/o/r/actions/runs/4",outcome:"clean",gaps_count:0,explicit_suites:false}' >"$TMP_ROOT/d4/meta.json"
: >"$TMP_ROOT/d4/gaps.tsv"

out="$(PATH="$TMP_ROOT/bin:$PATH" STUB_GH_DIR="$GH_STATE" GITHUB_REPOSITORY="o/r" \
  bash "$ROLLUP_SCRIPT" "$TMP_ROOT/d4" 2>&1)"
rc=$?
if [[ "$rc" -eq 0 && "$(jq -r '.state' "$GH_STATE/issue.json")" == "closed" ]] &&
  [[ "$(jq -r '.state_reason' "$GH_STATE/issue.json")" == "completed" ]] &&
  [[ "$out" == *"closed rollup #99 as completed"* ]]; then
  ok "rollup: closes rollup as completed once every tracked shard is clean"
else
  fail "rollup close: rc=$rc out=$out"
fi

out="$(PATH="$TMP_ROOT/bin:$PATH" STUB_GH_DIR="$GH_STATE" GITHUB_REPOSITORY="o/r" \
  bash "$ROLLUP_SCRIPT" "$TMP_ROOT/d1" 2>&1)"
rc=$?
if [[ "$rc" -eq 0 && "$(jq -r '.state' "$GH_STATE/issue.json")" == "open" ]] &&
  [[ "$out" == *"Reopened selection-audit rollup #99"* ]]; then
  ok "rollup: reopens completed rollup when a new gap appears"
else
  fail "rollup reopen: rc=$rc out=$out"
fi

jq '.state = "closed" | .state_reason = "not_planned"' "$GH_STATE/issue.json" >"$GH_STATE/issue.json.tmp"
mv "$GH_STATE/issue.json.tmp" "$GH_STATE/issue.json"
out="$(PATH="$TMP_ROOT/bin:$PATH" STUB_GH_DIR="$GH_STATE" GITHUB_REPOSITORY="o/r" \
  bash "$ROLLUP_SCRIPT" "$TMP_ROOT/d1" 2>&1)"
rc=$?
if [[ "$rc" -eq 0 && "$(jq -r '.state' "$GH_STATE/issue.json")" == "closed" ]] &&
  [[ "$out" == *"closed as not planned: left alone"* ]]; then
  ok "rollup: respects not_planned closure and leaves issue closed"
else
  fail "rollup not_planned: rc=$rc out=$out"
fi

jq -n '{shard:"0/1",commit:"eeee55555",run_url:"",outcome:"gaps",gaps_count:1,explicit_suites:true}' >"$TMP_ROOT/d5/meta.json"
printf 'suites/s1.test.sh\tfiles/f1.json\tselects no suite\n' >"$TMP_ROOT/d5/gaps.tsv"
out="$(PATH="$TMP_ROOT/bin:$PATH" STUB_GH_DIR="$GH_STATE" GITHUB_REPOSITORY="o/r" \
  bash "$ROLLUP_SCRIPT" "$TMP_ROOT/d5" 2>&1)"
rc=$?
if [[ "$rc" -eq 0 && "$out" == *"Explicit suite trace"* ]]; then
  ok "rollup: explicit suite trace skips modifying shard rollup"
else
  fail "rollup explicit: rc=$rc out=$out"
fi

test_harness::report
