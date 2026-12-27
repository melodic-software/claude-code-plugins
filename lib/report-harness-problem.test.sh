#!/usr/bin/env bash
# test-scope: lib/report-harness-problem.sh
set -euo pipefail

unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
HELPER="$SCRIPT_DIR/report-harness-problem.sh"
TEST_TMPDIR="$(mktemp -d)" || exit 2
trap 'rm -rf "$TEST_TMPDIR"' EXIT

PASS=0
FAIL=0

pass() {
  PASS=$((PASS + 1))
  printf 'ok   - %s\n' "$1"
}

fail() {
  FAIL=$((FAIL + 1))
  printf 'FAIL - %s\n' "$1" >&2
}

assert_eq() {
  local label="$1" want="$2" got="$3"
  if [[ "$want" == "$got" ]]; then
    pass "$label"
  else
    fail "$label (want: $want, got: $got)"
  fi
}

assert_contains() {
  local label="$1" hay="$2" needle="$3"
  if [[ "$hay" == *"$needle"* ]]; then
    pass "$label"
  else
    fail "$label (missing: $needle in: $hay)"
  fi
}

assert_absent() {
  local label="$1" hay="$2" needle="$3"
  if [[ "$hay" == *"$needle"* ]]; then
    fail "$label (unexpectedly present: $needle)"
  else
    pass "$label"
  fi
}

REPO="$TEST_TMPDIR/repo"
mkdir -p "$REPO"
git -C "$REPO" init -q

rc=0
bash "$HELPER" --lane bad/lane --kind missing_file --summary "x" >/dev/null 2>&1 || rc=$?
assert_eq "invalid lane with slash exits 2" "2" "$rc"

rc=0
bash "$HELPER" --lane work-loop --kind bogus_kind --summary "x" >/dev/null 2>&1 || rc=$?
assert_eq "unsupported kind exits 2" "2" "$rc"

out="$(bash "$HELPER" \
  --root "$REPO" \
  --lane work-loop \
  --kind silent_tool_failure \
  --tool "gh-api" \
  --repo "acme/widgets" \
  --run-id "run-42" \
  --stage "implement" \
  --summary "gh pr list returned empty stdout without exit error")"

if [[ -f "$out" ]]; then
  pass "wrote lane problem JSON file"
else
  fail "missing output file: $out"
fi
assert_eq "loop-lane schema matches" "loop-lane/harness-problems@1" "$(jq -r '.schema' "$out")"
assert_eq "harness-problem.v1 schema matches" "harness-problem.v1" "$(jq -r '.problems[0].schema' "$out")"
assert_eq "category mapped to silent-failure" "silent-failure" "$(jq -r '.problems[0].category' "$out")"
assert_eq "silentFailure set true" "true" "$(jq -r '.problems[0].silentFailure' "$out")"
assert_eq "flat harnessProblems entry prefixed" "silent_tool_failure: gh pr list returned empty stdout without exit error" "$(jq -r '.harnessProblems[0]' "$out")"
if grep -Fx '/.claude/lane-problems/' "$REPO/.git/info/exclude" >/dev/null; then
  pass "registered /.claude/lane-problems/ in .git/info/exclude"
else
  fail "missing exclude entry"
fi

long_tail="$(printf 'a%.0s' {1..340})"
secret_out="$(bash "$HELPER" \
  --root "$REPO" \
  --lane babysit-loop \
  --kind broken_credential \
  --tool "curl" \
  --summary $'Auth failed with ghp_1234567890abcdef1234567890 and sk-ant-secretkey1234567890 and Bearer eyJhbGciOiJIUzI1NiJ9 token=supersecret\n'"$long_tail")"

summary_got="$(jq -r '.problems[0].summary' "$secret_out")"
assert_absent "GitHub PAT redacted" "$summary_got" "ghp_1234567890"
assert_absent "Anthropic key redacted" "$summary_got" "sk-ant-secretkey"
assert_absent "Bearer token redacted" "$summary_got" "eyJhbGci"
assert_absent "token= value redacted" "$summary_got" "supersecret"
assert_contains "redaction marker present" "$summary_got" "[REDACTED]"
if ((${#summary_got} <= 300)); then
  pass "summary capped at <= 300 chars (${#summary_got})"
else
  fail "summary exceeded 300 chars: ${#summary_got}"
fi

for i in $(seq 1 6); do
  bash "$HELPER" --root "$REPO" --lane prune-lane --kind missing_file --summary "err-$i" --keep 4 >/dev/null
done
prune_count="$(find "$REPO/.claude/lane-problems" -maxdepth 1 -type f -name '*-prune-lane.json' | wc -l | tr -d ' ')"
assert_eq "pruned to keep=4 for prune-lane" "4" "$prune_count"
work_count="$(find "$REPO/.claude/lane-problems" -maxdepth 1 -type f -name '*-work-loop.json' | wc -l | tr -d ' ')"
assert_eq "other lane files untouched by prune" "1" "$work_count"

jsonl_sink="$TEST_TMPDIR/extra.jsonl"
bash "$HELPER" \
  --root "$REPO" \
  --lane ci-eval \
  --kind timeout \
  --tool "bwrap" \
  --summary "sandbox timed out" \
  --jsonl-out "$jsonl_sink" \
  --bridge-findings-buffer >/dev/null

if [[ -f "$jsonl_sink" ]]; then
  pass "wrote --jsonl-out sink"
else
  fail "missing --jsonl-out"
fi
assert_eq "jsonl-out has 1 line" "1" "$(wc -l <"$jsonl_sink" | tr -d ' ')"
fb_file="$REPO/.git/findings-buffer/findings.jsonl"
if [[ -f "$fb_file" ]]; then
  pass "bridged to findings-buffer/findings.jsonl"
else
  fail "missing findings-buffer file"
fi

unified="$(bash "$HELPER" read --root "$REPO")"
assert_contains "unified read includes lane-problems source" "$unified" '"source":"lane-problems"'
assert_contains "unified read includes findings-buffer source" "$unified" '"source":"findings-buffer"'

SYM_REPO="$TEST_TMPDIR/sym-repo"
mkdir -p "$SYM_REPO/.claude" "$TEST_TMPDIR/outside"
ln -s "$TEST_TMPDIR/outside" "$SYM_REPO/.claude/lane-problems"
rc=0
bash "$HELPER" --root "$SYM_REPO" --lane work-loop --kind missing_file --summary "blocked" >/dev/null 2>&1 || rc=$?
assert_eq "refuses symlinked lane-problems dir" "1" "$rc"

CONC_REPO="$TEST_TMPDIR/conc-repo"
mkdir -p "$CONC_REPO"
pids=()
for i in $(seq 1 12); do
  bash "$HELPER" --root "$CONC_REPO" --lane work-loop --kind silent_tool_failure --summary "concurrent-${i}" >/dev/null &
  pids+=("$!")
done
conc_rc=0
for pid in "${pids[@]}"; do
  wait "$pid" || conc_rc=1
done
assert_eq "12 concurrent appends all succeed" "0" "$conc_rc"
conc_count="$(find "$CONC_REPO/.claude/lane-problems" -maxdepth 1 -type f -name '*-work-loop.json' | wc -l | tr -d ' ')"
assert_eq "12 concurrent same-second appends preserve all 12 files" "12" "$conc_count"

SEQ_REPO="$TEST_TMPDIR/seq-repo"
mkdir -p "$SEQ_REPO"
FAKE_BIN="$TEST_TMPDIR/fake-bin"
mkdir -p "$FAKE_BIN"
cat >"$FAKE_BIN/date" <<'EOF'
#!/usr/bin/env bash
if [[ "${1:-}" == "-u" && "${2:-}" == "+%Y-%m-%dT%H:%M:%SZ" ]]; then
  echo "2026-12-27T12:00:00Z"
elif [[ "${1:-}" == "-u" && "${2:-}" == "+%Y%m%dT%H%M%SZ" ]]; then
  echo "20261227T120000Z"
else
  exec /bin/date "$@"
fi
EOF
chmod +x "$FAKE_BIN/date"
for i in 1 2 3 4; do
  PATH="$FAKE_BIN:$PATH" bash "$HELPER" --root "$SEQ_REPO" --lane work-loop --kind missing_file --summary "same-sec-${i}" --keep 2 >/dev/null
done
seq_summaries="$(bash "$HELPER" read --root "$SEQ_REPO" --lane work-loop | jq -r '.summary' | tr '\n' ',')"
assert_eq "same-second --keep 2 retains newest records 3 and 4 in order" "same-sec-3,same-sec-4," "$seq_summaries"

echo
echo "PASS=$PASS FAIL=$FAIL"
[[ "$FAIL" -eq 0 ]]
