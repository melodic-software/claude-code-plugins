#!/usr/bin/env bash
# test-scope: .github/scripts/pr-require-checks/reap-merge-group-zombies.sh .github/scripts/pr-require-checks/fixtures/* .github/workflows/pr-require-checks.yml
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REAPER="$SCRIPT_DIR/reap-merge-group-zombies.sh"
FIXTURE_QUEUE="$SCRIPT_DIR/fixtures/merge-queue-sample.json"
FIXTURE_RUNS="$SCRIPT_DIR/fixtures/workflow-runs-sample.json"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

PASS=0
FAIL=0
assert_eq() {
  local label="$1" expected="$2" actual="$3"
  if [[ "$expected" == "$actual" ]]; then
    echo "ok: $label"
    PASS=$((PASS + 1))
  else
    echo "FAIL: $label — expected '$expected', got '$actual'" >&2
    FAIL=$((FAIL + 1))
  fi
}

SHIM="$TMP/bin"
mkdir -p "$SHIM"
cat >"$SHIM/gh" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
printf '%s\n' "$*" >>"$FAKE_GH_LOG"
args=()
for a in "$@"; do
  [[ "$a" == "--include" || "$a" == "-i" || "$a" == "--paginate" ]] && continue
  args+=("$a")
done
set -- "${args[@]}"
if [[ "${1:-}" == "api" && "${2:-}" == "graphql" ]]; then
  if [[ -n "${FAKE_GQL_FAIL:-}" ]]; then
    exit 1
  fi
  cat "$FAKE_GQL_FILE"
  exit 0
fi
if [[ "${1:-}" == "api" && "${2:-}" == repos/*/actions/workflows/*/runs* ]]; then
  if [[ -n "${FAKE_RUNS_FAIL:-}" ]]; then
    exit 1
  fi
  status="${2#*status=}"
  status="${status%%&*}"
  if [[ -f "$FAKE_RUNS_DIR/$status.ndjson" ]]; then
    cat "$FAKE_RUNS_DIR/$status.ndjson"
  else
    printf '{"total_count":0,"workflow_runs":[]}\n'
  fi
  exit 0
fi
if [[ "${1:-}" == "api" && "${2:-}" == "--method" && "${3:-}" == "POST" && "${4:-}" == repos/*/actions/runs/*/cancel ]]; then
  id="${4#repos/*/actions/runs/}"
  id="${id%/cancel}"
  printf '%s\n' "$id" >>"$FAKE_CANCEL_LOG"
  if [[ "${FAKE_FAIL_CANCEL_ID:-}" == "$id" ]]; then
    exit 1
  fi
  exit 0
fi
echo "unexpected gh call: $*" >&2
exit 2
EOF
chmod +x "$SHIM/gh"

make_run() {
  local id="$1" sha="$2" status="$3" created="$4" branch="$5"
  jq -c --argjson id "$id" --arg sha "$sha" --arg status "$status" --arg created "$created" --arg branch "$branch" '
    .workflow_runs[0]
    | .id = $id
    | .head_sha = $sha
    | .status = $status
    | .created_at = $created
    | .head_branch = $branch
  ' "$FIXTURE_RUNS"
}

run_case() {
  local name="$1" gql="$2" runs_dir="$3"
  shift 3
  local case_dir="$TMP/$name"
  mkdir -p "$case_dir"
  printf '%s\n' "$gql" >"$case_dir/gql.json"
  : >"$case_dir/gh.log"
  : >"$case_dir/cancel.log"
  local rc=0 out
  out="$(
    env PATH="$SHIM:$PATH" \
      GITHUB_REPOSITORY="acme/widgets" \
      NOW_EPOCH="1700000100" \
      MIN_AGE_SECONDS="20" \
      FAKE_GQL_FILE="$case_dir/gql.json" \
      FAKE_RUNS_DIR="$runs_dir" \
      FAKE_GH_LOG="$case_dir/gh.log" \
      FAKE_CANCEL_LOG="$case_dir/cancel.log" \
      "$@" \
      bash "$REAPER" 2>&1
  )" || rc=$?
  LAST_RC="$rc"
  LAST_OUT="$out"
  LAST_CANCELS="$(tr '\n' ',' <"$case_dir/cancel.log" | sed 's/,$//')"
  LAST_GH_LOG="$case_dir/gh.log"
}

ACTIVE_SHA="$(jq -r '.data.repository.mergeQueue.entries.nodes[0].headCommit.oid' "$FIXTURE_QUEUE")"
GQL_ACTIVE="$(jq -c '.data.repository.mergeQueue.entries.nodes |= [.[0], {"headCommit": null}]' "$FIXTURE_QUEUE")"
GQL_EMPTY="$(jq -c '.data.repository.mergeQueue = null' "$FIXTURE_QUEUE")"

MIXED_DIR="$TMP/mixed-runs"
mkdir -p "$MIXED_DIR"
r101="$(make_run 101 "$ACTIVE_SHA" "in_progress" "2023-11-14T22:10:00Z" "gh-readonly-queue/main/pr-1-aaa")"
r102="$(make_run 102 "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb" "queued" "2023-11-14T22:10:00Z" "gh-readonly-queue/main/pr-2-bbb")"
r103="$(make_run 103 "cccccccccccccccccccccccccccccccccccccccc" "in_progress" "2023-11-14T22:14:30Z" "gh-readonly-queue/main/pr-3-ccc")"
r104="$(make_run 104 "dddddddddddddddddddddddddddddddddddddddd" "queued" "2023-11-14T22:14:55Z" "gh-readonly-queue/main/pr-4-ddd")"
r105="$(make_run 105 "eeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee" "queued" "2023-11-14T22:10:00Z" "gh-readonly-queue/release/pr-5-eee")"
r106="$(make_run 106 "ffffffffffffffffffffffffffffffffffffffff" "queued" "2023-11-14T22:10:00Z" "gh-readonly-queue/main/pr-6-fff")"
r107="$(make_run 107 "1111111111111111111111111111111111111111" "queued" "2023-11-14T22:09:00Z" "gh-readonly-queue/main/pr-7-111")"

{
  jq -cn --argjson r2 "$r102" --argjson r4 "$r104" --argjson r5 "$r105" --argjson r6 "$r106" '{"total_count":5,"workflow_runs":[$r2,$r4,$r5,$r6]}'
  jq -cn --argjson r7 "$r107" '{"total_count":5,"workflow_runs":[$r7]}'
} >"$MIXED_DIR/queued.ndjson"
jq -cn --argjson r1 "$r101" --argjson r3 "$r103" '{"total_count":2,"workflow_runs":[$r1,$r3]}' >"$MIXED_DIR/in_progress.ndjson"

run_case "mixed" "$GQL_ACTIVE" "$MIXED_DIR" \
  BASE_BRANCH="refs/heads/main" \
  CURRENT_HEAD_SHA="ffffffffffffffffffffffffffffffffffffffff"
assert_eq "mixed: exit 0" "0" "$LAST_RC"
assert_eq "mixed: cancels only main zombies across pages (102, 103, 107), sparing active, young, current, and release-branch runs" "102,103,107" "$LAST_CANCELS"
assert_eq "mixed: strips refs/heads/ from BASE_BRANCH" "yes" "$(grep -q 'branch=main' "$LAST_GH_LOG" && echo yes || echo no)"
assert_eq "mixed: passes --paginate when listing runs" "yes" "$(grep -q -- '--paginate' "$LAST_GH_LOG" && echo yes || echo no)"

run_case "cancel-partial-fail" "$GQL_ACTIVE" "$MIXED_DIR" \
  CURRENT_HEAD_SHA="ffffffffffffffffffffffffffffffffffffffff" \
  FAKE_FAIL_CANCEL_ID="102"
assert_eq "cancel-partial-fail: exit 0" "0" "$LAST_RC"
assert_eq "cancel-partial-fail: attempts 102, 103, and 107" "102,103,107" "$LAST_CANCELS"
assert_eq "cancel-partial-fail: reports 2 reaped" "yes" "$(grep -q 'Reaped 2 superseded' <<<"$LAST_OUT" && echo yes || echo no)"

run_case "gql-fail" "{}" "$MIXED_DIR" FAKE_GQL_FAIL="1"
assert_eq "gql-fail: exit 0" "0" "$LAST_RC"
assert_eq "gql-fail: cancels nothing" "" "$LAST_CANCELS"

run_case "empty-queue" "$GQL_EMPTY" "$MIXED_DIR"
assert_eq "empty-queue: exit 0" "0" "$LAST_RC"
assert_eq "empty-queue: cancels nothing" "" "$LAST_CANCELS"

run_case "runs-fail" "$GQL_ACTIVE" "$MIXED_DIR" FAKE_RUNS_FAIL="1"
assert_eq "runs-fail: exit 0" "0" "$LAST_RC"
assert_eq "runs-fail: cancels nothing" "" "$LAST_CANCELS"

LARGE_DIR="$TMP/large-runs"
mkdir -p "$LARGE_DIR"
jq -cn \
  --arg active_sha "$ACTIVE_SHA" \
  --slurpfile sample "$FIXTURE_RUNS" '
  ($sample[0].workflow_runs[0] + {padding: ("x" * 2048)}) as $base
  | {
      total_count: 140,
      workflow_runs: [
        ($base | .id = 2001 | .head_sha = "2222222222222222222222222222222222222222" | .status = "queued" | .created_at = "2023-11-14T22:10:00Z" | .head_branch = "gh-readonly-queue/main/pr-2001"),
        (range(0; 70) as $i | $base | .id = (3000 + $i) | .head_sha = $active_sha | .status = "queued" | .created_at = "2023-11-14T22:10:00Z" | .head_branch = "gh-readonly-queue/main/pr-active")
      ]
    },
    {
      total_count: 140,
      workflow_runs: [
        ($base | .id = 2002 | .head_sha = "3333333333333333333333333333333333333333" | .status = "queued" | .created_at = "2023-11-14T22:10:00Z" | .head_branch = "gh-readonly-queue/main/pr-2002"),
        ($base | .id = 2004 | .head_sha = "4444444444444444444444444444444444444444" | .status = "queued" | .created_at = "2023-11-14T22:14:55Z" | .head_branch = "gh-readonly-queue/main/pr-young"),
        (range(70; 140) as $i | $base | .id = (3000 + $i) | .head_sha = $active_sha | .status = "queued" | .created_at = "2023-11-14T22:10:00Z" | .head_branch = "gh-readonly-queue/main/pr-active")
      ]
    }
' >"$LARGE_DIR/queued.ndjson"
jq -cn \
  --arg active_sha "$ACTIVE_SHA" \
  --slurpfile sample "$FIXTURE_RUNS" '
  ($sample[0].workflow_runs[0] + {padding: ("y" * 2048)}) as $base
  | {
      total_count: 3,
      workflow_runs: [
        ($base | .id = 2002 | .head_sha = "3333333333333333333333333333333333333333" | .status = "in_progress" | .created_at = "2023-11-14T22:10:00Z" | .head_branch = "gh-readonly-queue/main/pr-2002"),
        ($base | .id = 2003 | .head_sha = "5555555555555555555555555555555555555555" | .status = "in_progress" | .created_at = "2023-11-14T22:10:00Z" | .head_branch = "gh-readonly-queue/main/pr-2003"),
        ($base | .id = 2005 | .head_sha = $active_sha | .status = "in_progress" | .created_at = "2023-11-14T22:10:00Z" | .head_branch = "gh-readonly-queue/main/pr-active")
      ]
    }
' >"$LARGE_DIR/in_progress.ndjson"

large_bytes="$(wc -c <"$LARGE_DIR/queued.ndjson")"
assert_eq "large-payload: fixture exceeds 256 KiB" "yes" "$( ((large_bytes > 262144)) && echo yes || echo no)"

LARGE_TMP="$TMP/large-tmpdir"
LARGE_RUNNER="$TMP/large-runner"
mkdir -p "$LARGE_TMP" "$LARGE_RUNNER"
run_case "large-payload" "$GQL_ACTIVE" "$LARGE_DIR" TMPDIR="$LARGE_TMP" RUNNER_TEMP="$LARGE_RUNNER"
assert_eq "large-payload: exit 0 without MAX_ARG_STRLEN failure" "0" "$LAST_RC"
assert_eq "large-payload: cancels deduplicated zombies across pages and statuses (2001, 2002, 2003)" "2001,2002,2003" "$LAST_CANCELS"
assert_eq "large-payload: reports 3 reaped" "yes" "$(grep -q 'Reaped 3 superseded' <<<"$LAST_OUT" && echo yes || echo no)"
assert_eq "large-payload: cleans up temp directory on exit" "" "$(ls -A "$LARGE_TMP")"
assert_eq "large-payload: preserves api-budget exit trap" "yes" "$(grep -q '::notice title=api-calls::github-token=' <<<"$LAST_OUT" && echo yes || echo no)"

echo "PASS=$PASS FAIL=$FAIL"
[[ "$FAIL" -eq 0 ]]
