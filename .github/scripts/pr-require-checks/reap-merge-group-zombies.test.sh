#!/usr/bin/env bash
# test-scope: .github/scripts/pr-require-checks/reap-merge-group-zombies.sh .github/workflows/pr-reap-merge-group-zombies.yml
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REAPER="$SCRIPT_DIR/reap-merge-group-zombies.sh"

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
  [[ "$a" == "--include" || "$a" == "-i" ]] && continue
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
  cat "$FAKE_RUNS_FILE"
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

run_case() {
  local name="$1" gql="$2" runs="$3"
  shift 3
  local case_dir="$TMP/$name"
  mkdir -p "$case_dir"
  printf '%s\n' "$gql" >"$case_dir/gql.json"
  printf '%s\n' "$runs" >"$case_dir/runs.json"
  : >"$case_dir/gh.log"
  : >"$case_dir/cancel.log"
  local rc=0 out
  out="$(
    env PATH="$SHIM:$PATH" \
      GITHUB_REPOSITORY="acme/widgets" \
      NOW_EPOCH="1700000100" \
      MIN_AGE_SECONDS="20" \
      FAKE_GQL_FILE="$case_dir/gql.json" \
      FAKE_RUNS_FILE="$case_dir/runs.json" \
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

# NOW_EPOCH=1700000100 is 2023-11-14T22:15:00Z; cutoff=1700000080 is 2023-11-14T22:14:40Z.
GQL_ACTIVE='{"data":{"repository":{"mergeQueue":{"entries":{"nodes":[{"headCommit":{"oid":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"}},{"headCommit":null}]}}}}}'
RUNS_MIXED='{"workflow_runs":[
  {"id":101,"head_sha":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa","status":"in_progress","created_at":"2023-11-14T22:10:00Z"},
  {"id":102,"head_sha":"bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb","status":"queued","created_at":"2023-11-14T22:10:00Z"},
  {"id":103,"head_sha":"cccccccccccccccccccccccccccccccccccccccc","status":"in_progress","created_at":"2023-11-14T22:14:30Z"},
  {"id":104,"head_sha":"dddddddddddddddddddddddddddddddddddddddd","status":"queued","created_at":"2023-11-14T22:14:55Z"},
  {"id":105,"head_sha":"eeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee","status":"completed","created_at":"2023-11-14T22:10:00Z"},
  {"id":106,"head_sha":"ffffffffffffffffffffffffffffffffffffffff","status":"queued","created_at":"2023-11-14T22:10:00Z"}
]}'

# Case 1: cancels only superseded active runs older than MIN_AGE_SECONDS, keeps active queue SHA, CURRENT_HEAD_SHA, young runs, and completed runs.
run_case "mixed" "$GQL_ACTIVE" "$RUNS_MIXED" \
  BASE_BRANCH="refs/heads/main" \
  CURRENT_HEAD_SHA="ffffffffffffffffffffffffffffffffffffffff"
assert_eq "mixed: exit 0" "0" "$LAST_RC"
assert_eq "mixed: cancels only 102 and 103" "102,103" "$LAST_CANCELS"
assert_eq "mixed: strips refs/heads/ from BASE_BRANCH" "yes" "$(grep -q 'branch=main' "$LAST_GH_LOG" && echo yes || echo no)"

# Case 2: continues cancelling when one cancel POST fails (e.g., 409 already completed).
run_case "cancel-partial-fail" "$GQL_ACTIVE" "$RUNS_MIXED" \
  CURRENT_HEAD_SHA="ffffffffffffffffffffffffffffffffffffffff" \
  FAKE_FAIL_CANCEL_ID="102"
assert_eq "cancel-partial-fail: exit 0" "0" "$LAST_RC"
assert_eq "cancel-partial-fail: attempts both 102 and 103" "102,103" "$LAST_CANCELS"
assert_eq "cancel-partial-fail: reports 1 reaped" "yes" "$(grep -q 'Reaped 1 superseded' <<<"$LAST_OUT" && echo yes || echo no)"

# Case 3: GraphQL failure fails open and cancels nothing.
run_case "gql-fail" "{}" "$RUNS_MIXED" FAKE_GQL_FAIL="1"
assert_eq "gql-fail: exit 0" "0" "$LAST_RC"
assert_eq "gql-fail: cancels nothing" "" "$LAST_CANCELS"

# Case 4: empty mergeQueue and no CURRENT_HEAD_SHA cancels nothing.
run_case "empty-queue" '{"data":{"repository":{"mergeQueue":null}}}' "$RUNS_MIXED"
assert_eq "empty-queue: exit 0" "0" "$LAST_RC"
assert_eq "empty-queue: cancels nothing" "" "$LAST_CANCELS"

# Case 5: runs list API failure fails open and cancels nothing.
run_case "runs-fail" "$GQL_ACTIVE" "{}" FAKE_RUNS_FAIL="1"
assert_eq "runs-fail: exit 0" "0" "$LAST_RC"
assert_eq "runs-fail: cancels nothing" "" "$LAST_CANCELS"

echo "PASS=$PASS FAIL=$FAIL"
[[ "$FAIL" -eq 0 ]]
