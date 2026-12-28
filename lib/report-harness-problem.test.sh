#!/usr/bin/env bash
# test-scope: lib/report-harness-problem.sh lib/report-harness-problem-redact.jq
set -euo pipefail
shopt -s inherit_errexit 2>/dev/null || true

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

redacted_summary() {
  local file
  file="$(bash "$HELPER" --root "$REPO" --lane redact-lane --kind broken_credential --summary-stdin)"
  jq -r '.problems[0].summary' "$file"
}

assert_redacts() {
  local label="$1" text="$2" secret="$3" got
  got="$(redacted_summary <<<"$text")"
  assert_absent "$label redacted" "$got" "$secret"
  assert_contains "$label leaves the marker" "$got" "[REDACTED]"
  assert_contains "$label keeps the text before it" "$got" "probe failed"
}

filler="Zx9Qw7Er5Ty3Ui1Op0As"
assert_redacts "PKCS#8 PEM" "probe failed -----BEGIN ""PRIVATE KEY----- $filler" "$filler"
assert_redacts "labeled PEM" "probe failed -----BEGIN RSA ""PRIVATE KEY----- $filler" "$filler"
assert_redacts "JSON-quoted token" 'probe failed {"token": "'"$filler"'"}' "$filler"
assert_redacts "escaped JSON token" 'probe failed {\"token\": \"'"$filler"'\"}' "$filler"
assert_redacts "quoted value with spaces" "probe failed password='open $filler sesame'" "$filler"
assert_redacts "AWS_SECRET_ACCESS_KEY" "probe failed AWS_SECRET_ACCESS_KEY=$filler" "$filler"
assert_redacts "Slack bot token" "probe failed xox""b-123456789012-$filler" "$filler"
assert_redacts "JWT" "probe failed eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxMjM0NTY3ODkwIn0.$filler" "$filler"
assert_redacts "AWS temporary key id" "probe failed AS""IAZX9QW7ER5TY3UI1O" "ZX9QW7ER5TY3UI1O"
assert_redacts "URL userinfo" "probe failed https://deploy:$filler@example.com/repo" "$filler"
assert_contains "URL userinfo redaction keeps the host" \
  "$(redacted_summary <<<"probe failed https://deploy:$filler@example.com/repo")" "@example.com/repo"
assert_redacts "bare GitLab token" "probe failed glpat""-$filler" "$filler"
assert_redacts "bare npm token" "probe failed npm""_$filler$filler" "$filler"
for prefix in sk_live sk_test rk_live rk_test sk_prod; do
  assert_redacts "bare Stripe $prefix key" "probe failed ${prefix}_$filler" "$filler"
done
for prefix in ABIA ACCA; do
  assert_redacts "AWS $prefix key id" "probe failed ${prefix}ZX9QW7ER5TY3UI1O" "ZX9QW7ER5TY3UI1O"
done
assert_redacts "Authorization: Basic header" "probe failed Authorization: Basic dXNlcjpwYXNz" "dXNlcjpwYXNz"
assert_redacts "Authorization header with a plain-word value" "probe failed authorization: bearer opensesame" "opensesame"
assert_redacts "bare Basic value" "probe failed Basic dXNlcjpwYXNz" "dXNlcjpwYXNz"
assert_redacts "Bearer JWT head" "probe failed Bearer eyJhbGciOiJIUzI1NiJ9" "eyJhbGciOi"
assert_redacts "Bearer value with a digit" "probe failed Bearer tok_1234567890" "tok_1234567890"
assert_redacts "Bearer value with a separator" "probe failed Bearer open-sesame-please" "sesame"
cli_val="fixture_val_${filler:0:8}"
assert_redacts "Authorization: token header" "probe failed Authorization: token $cli_val" "$cli_val"
assert_redacts "--password flag" "probe failed mysql --pass""word $cli_val" "$cli_val"
assert_redacts "--token flag" "probe failed gh --tok""en $cli_val" "$cli_val"
assert_redacts "--api-key flag with a quoted value" "probe failed cli --api-""key 'open $filler sesame'" "sesame"
assert_redacts "--client-secret flag" "probe failed cli --client-""secret ab,cd;ef" "cd;ef"
assert_redacts "single-dash -auth-token flag" "probe failed cli -auth-""token $cli_val" "$cli_val"
assert_eq "a flag keeps its name and the text after its value" "gh --token [REDACTED] exited 1" \
  "$(redacted_summary <<<"gh --tok""en $cli_val exited 1")"
assert_redacts "bare Hugging Face token" "probe failed hf_""$filler" "$filler"
assert_redacts "bare Slack app token" "probe failed xapp""-1-A0123-$filler" "$filler"
assert_redacts "bare PyPI token" "probe failed pypi""-AgEIcHlwaS5vcmc$filler" "$filler"
assert_redacts "Slack webhook URL" "probe failed https://hooks.slack.com/services/T00/B00/XXXX" "T00/B00/XXXX"
assert_redacts "URL userinfo cut before the @" "probe failed https://deploy:$filler" "$filler"
for prose in "basic validation failed" "bearer credentials expired" "Basic Authentication failed." \
  "the bearer credentials." "npm_config_registry is unset" "nothing listens on http://localhost:8080" \
  "see https://example.com:8443/status" "cannot open file://C:/srv/x" "token bucket full" \
  "the password policy changed" "ran with --token-count 5" "the refresh-token expired early" "mkdir -p build/out" \
  "see https://slack.com/services/list"; do
  assert_eq "ordinary prose is unchanged: $prose" "$prose" "$(redacted_summary <<<"$prose")"
done
assert_eq "redact-json redacts strings at any depth and keeps the other values" \
  '[{"a":"x https://[REDACTED]@h","n":3,"b":[null,"ok"]}]' \
  "$(printf '[{"a":"x https://u:%s@h","n":3,"b":[null,"ok"]}]' "$filler" | bash "$HELPER" redact-json)"
rc=0
printf 'not json' | bash "$HELPER" redact-json >/dev/null 2>&1 || rc=$?
assert_eq "redact-json fails on invalid JSON" "yes" "$( ((rc != 0)) && echo yes || echo no)"

assert_eq "ordinary text is left alone" "3 tokens over https://example.com:8080/a" \
  "$(redacted_summary <<<"3 tokens over https://example.com:8080/a")"

canary="$TEST_TMPDIR/expanded"
printf '%s' "quoted \$(touch $canary) stays text" >"$TEST_TMPDIR/shell-syntax.txt"
stdin_out="$(bash "$HELPER" --root "$REPO" --lane input-lane --kind other --summary-stdin <"$TEST_TMPDIR/shell-syntax.txt")"
assert_eq "--summary-stdin keeps shell syntax as text" "$(cat "$TEST_TMPDIR/shell-syntax.txt")" \
  "$(jq -r '.problems[0].summary' "$stdin_out")"
assert_eq "--summary-stdin expands nothing" "no" "$([[ -e "$canary" ]] && echo yes || echo no)"
dash_out="$(printf 'from dash' | bash "$HELPER" --root "$REPO" --lane input-lane --kind other --summary -)"
assert_eq "--summary - reads stdin" "from dash" "$(jq -r '.problems[0].summary' "$dash_out")"
printf 'from file\n' >"$TEST_TMPDIR/detail.txt"
file_out="$(bash "$HELPER" --root "$REPO" --lane input-lane --kind other --summary-file "$TEST_TMPDIR/detail.txt")"
assert_eq "--summary-file reads the file" "from file" "$(jq -r '.problems[0].summary' "$file_out")"
big_out="$(head -c 300000 /dev/zero | tr '\0' 'b' | bash "$HELPER" --root "$REPO" --lane input-lane --kind other --summary-stdin)"
assert_eq "an oversized stdin is capped, not refused" "300" "$(jq -r '.problems[0].summary | length' "$big_out")"

assert_append_fails() {
  local label="$1" want="$2" got=0
  shift 2
  bash "$HELPER" --root "$REPO" "$@" >/dev/null 2>&1 </dev/null || got=$?
  assert_eq "$label" "$want" "$got"
}
ln -s "$TEST_TMPDIR/detail.txt" "$TEST_TMPDIR/detail-link.txt"
assert_append_fails "--summary-file refuses a symlink" 1 \
  --lane input-lane --kind other --summary-file "$TEST_TMPDIR/detail-link.txt"
assert_append_fails "--summary-file rejects a missing file" 2 \
  --lane input-lane --kind other --summary-file "$TEST_TMPDIR/absent.txt"
assert_append_fails "two summary sources are rejected" 2 \
  --lane input-lane --kind other --summary x --summary-file "$TEST_TMPDIR/detail.txt"
assert_append_fails "a 65-character lane is rejected" 2 \
  --lane "$(printf 'l%.0s' {1..65})" --kind other --summary x
assert_append_fails "a 64-character lane is accepted" 0 \
  --lane "$(printf 'l%.0s' {1..64})" --kind other --summary x
assert_append_fails "--no-lane-file needs --jsonl-out" 2 --lane input-lane --kind other --summary x --no-lane-file

usage_text="$(bash "$HELPER" --help 2>&1 || true)"
for kind in missing_file broken_credential silent_tool_failure hook_misbehavior env_mismatch timeout other; do
  assert_contains "usage names the kind $kind" "$usage_text" "$kind"
  assert_append_fails "kind $kind is accepted" 0 --lane input-lane --kind "$kind" --summary x
done

OVERLAP_REPO="$TEST_TMPDIR/overlap-repo"
mkdir -p "$OVERLAP_REPO"
for lane in work-loop babysit-loop loop loop loop; do
  bash "$HELPER" --root "$OVERLAP_REPO" --lane "$lane" --kind other --summary x --keep 1 >/dev/null
done
overlap_dir="$OVERLAP_REPO/.claude/lane-problems"
printf '{"lane":"loop","harnessProblems":["other: by hand"]}\n' >"$overlap_dir/20200101T000000Z-loop.json"
bash "$HELPER" --root "$OVERLAP_REPO" --lane loop --kind other --summary x --keep 1 >/dev/null
assert_eq "pruning lane loop keeps the overlapping lanes and drops its own old files" \
  "babysit-loop.json loop.json work-loop.json " \
  "$(find "$overlap_dir" -name '*.json' -exec basename {} \; | sed -E 's/^[0-9]{8}T[0-9]{6}Z(-[0-9]+)?-//' | sort | tr '\n' ' ')"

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

printf '%s\n' \
  '{"obs_id":"0123456789abcdef","ts":"2026-12-27T12:00:00Z","kind":"codify-note","signal":"prefer rg over grep"}' \
  '{"obs_id":"fedcba9876543210","ts":"2026-12-27T12:00:00Z","producer":"scanner","summary":"unrelated finding"}' \
  'not json' >>"$fb_file"
unified="$(bash "$HELPER" read --root "$REPO")"
assert_contains "unified read includes lane-problems source" "$unified" '"source":"lane-problems"'
assert_absent "a codify note is not a harness problem" "$unified" "prefer rg over grep"
assert_absent "an unrelated finding is not a harness problem" "$unified" "unrelated finding"
assert_eq "a bridged record is emitted once" "1" "$(grep -c 'sandbox timed out' <<<"$unified")"

rm -f "$REPO/.claude/lane-problems/"*-ci-eval.json
bash "$HELPER" --root "$REPO" --lane other-lane --kind timeout --summary "later" --bridge-findings-buffer >/dev/null
unified="$(bash "$HELPER" read --root "$REPO")"
assert_eq "a bridged record whose lane file is gone comes from the buffer" "findings-buffer" \
  "$(jq -r 'select(.lane == "ci-eval") | .source' <<<"$unified")"

wide="$(printf '\360\237\224\245%.0s' {1..300})"
printf '%s' "$wide" | bash "$HELPER" --root "$REPO" --lane wide-lane --kind other --tool "$wide" --repo "$wide" \
  --run-id "$wide" --stage "$wide" --summary-stdin --bridge-findings-buffer >/dev/null
wide_row="$(tail -n 1 "$fb_file")"
assert_eq "an oversized bridged row is marked truncated" "true" "$(jq -r '.truncated' <<<"$wide_row")"
if (($(printf '%s' "$wide_row" | wc -c) <= 2048)); then
  pass "a bridged row fits the buffer's 2048-byte cap"
else
  fail "bridged row exceeds 2048 bytes"
fi
assert_eq "a truncated bridged row is emitted once" "1" \
  "$(bash "$HELPER" read --root "$REPO" --lane wide-lane | wc -l | tr -d ' ')"

RUNS_REPO="$TEST_TMPDIR/runs-repo"
mkdir -p "$RUNS_REPO"
git -C "$RUNS_REPO" init -q
runs_buffer="$RUNS_REPO/.git/findings-buffer/findings.jsonl"
for run in run-a run-b run-b; do
  bash "$HELPER" --root "$RUNS_REPO" --lane work-loop --kind timeout --tool gh --run-id "$run" --summary "same problem" \
    --bridge-findings-buffer >/dev/null
done
runs_read() { bash "$HELPER" read --root "$RUNS_REPO" | jq -r "[.source, .runId] | join(\" \")" | sort | tr '\n' ','; }
assert_eq "every report of the same problem gets its own 16-hex obs_id" "3" \
  "$(jq -r '.obs_id' "$runs_buffer" | grep -E '^[0-9a-f]{16}$' | sort -u | wc -l | tr -d ' ')"
assert_eq "the lane files carry the obs_ids of their bridged rows" "$(jq -r '.obs_id' "$runs_buffer" | sort)" \
  "$(cat "$RUNS_REPO/.claude/lane-problems/"*.json | jq -r '.problems[0].obs_id' | sort)"
assert_eq "each run is read once while its lane file exists" \
  "lane-problems run-a,lane-problems run-b,lane-problems run-b," "$(runs_read)"
run_a_file="$(grep -l run-a "$RUNS_REPO/.claude/lane-problems/"*.json)"
rm -f -- "$run_a_file"
assert_eq "a run whose lane file is gone is read from the buffer beside the other runs" \
  "findings-buffer run-a,lane-problems run-b,lane-problems run-b," "$(runs_read)"
for lane_file in "$RUNS_REPO/.claude/lane-problems/"*.json; do
  jq -c 'del(.problems[].obs_id)' "$lane_file" >"$TEST_TMPDIR/older.json"
  cp "$TEST_TMPDIR/older.json" "$lane_file"
done
assert_eq "an older lane file without obs_id still matches its bridged row, and only its own run's" \
  "findings-buffer run-a,lane-problems run-b,lane-problems run-b," "$(runs_read)"

DIAG_DIR="$TEST_TMPDIR/diagnostics"
mkdir -p "$DIAG_DIR"
for i in 1 2 3 4; do
  diag_out="$(bash "$HELPER" --root "$SCRIPT_DIR" --lane hook-audit --kind hook_misbehavior --summary "failure-$i" \
    --jsonl-out "$DIAG_DIR/failures-20261227.jsonl" --jsonl-max-lines 3 --no-lane-file)"
done
assert_eq "--no-lane-file prints the JSONL path" "$DIAG_DIR/failures-20261227.jsonl" "$diag_out"
assert_eq "--jsonl-max-lines keeps the newest lines" "failure-2,failure-3,failure-4," \
  "$(jq -r '.summary' "$DIAG_DIR/failures-20261227.jsonl" | tr '\n' ',')"
assert_eq "read --diagnostics-dir returns the JSONL records" "3" \
  "$(bash "$HELPER" read --root "$REPO" --lane hook-audit --diagnostics-dir "$DIAG_DIR" | grep -c '"source":"plugin-diagnostics"')"

link_tools() {
  local dir="$1" tool real
  shift
  mkdir -p "$dir"
  for tool in "$@"; do
    real="$(command -v "$tool")" || continue
    ln -s "$real" "$dir/$tool"
  done
}
CORE_TOOLS=(bash jq git mkdir rmdir mktemp ln rm mv cat head tail tr wc grep date dirname basename find sort cut sleep env sha256sum)
concurrent_appends() {
  local label="$1" bin="$2" repo="$3" i pid rc=0 pids=()
  mkdir -p "$repo"
  git -C "$repo" init -q
  for i in $(seq 1 6); do
    PATH="$bin" bash "$HELPER" --root "$repo" --lane work-loop --kind other --summary "c-$i" \
      --bridge-findings-buffer >/dev/null &
    pids+=("$!")
  done
  for pid in "${pids[@]}"; do
    wait "$pid" || rc=1
  done
  assert_eq "$label: concurrent appends succeed" "0" "$rc"
  assert_eq "$label: no bridged row is lost" "6" \
    "$(jq -r '.problem.summary' "$repo/.git/findings-buffer/findings.jsonl" | sort -u | wc -l | tr -d ' ')"
}
link_tools "$TEST_TMPDIR/mkdir-bin" "${CORE_TOOLS[@]}" no-such-optional-tool
link_tools "$TEST_TMPDIR/nosha-bin" "${CORE_TOOLS[@]}"
rm -f "$TEST_TMPDIR/nosha-bin/sha256sum"
concurrent_appends "no sha tool" "$TEST_TMPDIR/nosha-bin" "$TEST_TMPDIR/nosha-repo"
assert_eq "without a sha tool the obs_ids are still distinct 16-hex values" "6" \
  "$(jq -r '.obs_id' "$TEST_TMPDIR/nosha-repo/.git/findings-buffer/findings.jsonl" | grep -E '^[0-9a-f]{16}$' | sort -u | wc -l | tr -d ' ')"
MKDIR_REPO="$TEST_TMPDIR/mkdir-repo"
concurrent_appends "mkdir lock" "$TEST_TMPDIR/mkdir-bin" "$MKDIR_REPO"
link_tools "$TEST_TMPDIR/lax-mkdir-bin" "${CORE_TOOLS[@]}"
rm -f "$TEST_TMPDIR/lax-mkdir-bin/mkdir"
printf '#!/bin/sh\n"%s" "$@" 2>/dev/null || [ -d "$1" ] || [ -d "$2" ]\n' "$(command -v mkdir)" >"$TEST_TMPDIR/lax-mkdir-bin/mkdir"
chmod +x "$TEST_TMPDIR/lax-mkdir-bin/mkdir"
concurrent_appends "a mkdir that succeeds on an existing directory" "$TEST_TMPDIR/lax-mkdir-bin" "$TEST_TMPDIR/lax-mkdir-repo"
assert_eq "a mkdir that succeeds on an existing directory: every lane file is kept" "6" \
  "$(find "$TEST_TMPDIR/lax-mkdir-repo/.claude/lane-problems" -name '*.json' | wc -l | tr -d ' ')"
if [[ -e "$MKDIR_REPO/.git/findings-buffer/.lockdir" ]]; then
  fail "the lock directory is left behind"
else
  pass "the lock directory is removed"
fi
if perl -MConfig -e 'exit !$Config{d_flock}' 2>/dev/null; then
  link_tools "$TEST_TMPDIR/perl-bin" "${CORE_TOOLS[@]}" perl
  concurrent_appends "perl lock" "$TEST_TMPDIR/perl-bin" "$TEST_TMPDIR/perl-repo"
fi
sleep 0 &
dead_pid=$!
wait "$dead_pid"
mkdir "$MKDIR_REPO/.git/findings-buffer/.lockdir"
printf '%s\n' "$dead_pid" >"$MKDIR_REPO/.git/findings-buffer/.lockdir/pid"
rc=0
stale_err="$(PATH="$TEST_TMPDIR/mkdir-bin" bash "$HELPER" --root "$MKDIR_REPO" --lane work-loop --kind other \
  --summary x --bridge-findings-buffer 2>&1 >/dev/null)" || rc=$?
assert_eq "a stale lock directory fails the append" "1" "$rc"
assert_contains "a stale lock directory is named" "$stale_err" "is stale"

temp_files() { find "$1/.claude/lane-problems" -name '.tmp.*' | wc -l | tr -d ' '; }
mkdir "$MKDIR_REPO/.claude/lane-problems/.lockdir"
printf '%s\n' "$dead_pid" >"$MKDIR_REPO/.claude/lane-problems/.lockdir/pid"
rc=0
PATH="$TEST_TMPDIR/mkdir-bin" bash "$HELPER" --root "$MKDIR_REPO" --lane work-loop --kind other --summary x \
  >/dev/null 2>&1 || rc=$?
assert_eq "a stale lane-problems lock fails the append" "1" "$rc"
assert_eq "a failed lock directory leaves no temporary file" "0" "$(temp_files "$MKDIR_REPO")"
LOCKLINK_REPO="$TEST_TMPDIR/locklink-repo"
mkdir -p "$LOCKLINK_REPO/.claude/lane-problems"
ln -s "$TEST_TMPDIR/elsewhere" "$LOCKLINK_REPO/.claude/lane-problems/.lock"
assert_eq "a symlinked lock file leaves no temporary file" "1 0" \
  "$(rc=0 && { bash "$HELPER" --root "$LOCKLINK_REPO" --lane work-loop --kind other --summary x >/dev/null 2>&1 || rc=$?; } &&
    echo "$rc $(temp_files "$LOCKLINK_REPO")")"

link_tools "$TEST_TMPDIR/nolink-bin" "${CORE_TOOLS[@]}"
rm -f "$TEST_TMPDIR/nolink-bin/ln"
printf '#!/bin/sh\nexit 1\n' >"$TEST_TMPDIR/nolink-bin/ln"
chmod +x "$TEST_TMPDIR/nolink-bin/ln"
NOLINK_REPO="$TEST_TMPDIR/nolink-repo"
concurrent_appends "no hard links" "$TEST_TMPDIR/nolink-bin" "$NOLINK_REPO"
assert_eq "without hard links every lane file is complete" "6" \
  "$(cat "$NOLINK_REPO/.claude/lane-problems/"*.json | jq -r '.problems[0].summary' | sort -u | wc -l | tr -d ' ')"
assert_eq "without hard links no temporary file is left" "0" "$(temp_files "$NOLINK_REPO")"
rm -f "$TEST_TMPDIR/nolink-bin/mv"
cp "$TEST_TMPDIR/nolink-bin/ln" "$TEST_TMPDIR/nolink-bin/mv"
rc=0
PATH="$TEST_TMPDIR/nolink-bin" bash "$HELPER" --root "$NOLINK_REPO" --lane other-lane --kind other --summary x \
  >/dev/null 2>&1 || rc=$?
assert_eq "a claim that can neither link nor move fails and leaves no file" "1 0" \
  "$rc $(find "$NOLINK_REPO/.claude/lane-problems" -name '*other-lane*' | wc -l | tr -d ' ')"

NOCLAIM_REPO="$TEST_TMPDIR/noclaim-repo"
mkdir -p "$NOCLAIM_REPO" "$TEST_TMPDIR/noclaim-bin"
cat >"$TEST_TMPDIR/noclaim-bin/ln" <<'EOF'
#!/usr/bin/env bash
rm -rf "$(dirname "$2")"
exit 1
EOF
chmod +x "$TEST_TMPDIR/noclaim-bin/ln"
rc=0
noclaim_err="$(PATH="$TEST_TMPDIR/noclaim-bin:$PATH" bash "$HELPER" --root "$NOCLAIM_REPO" --lane work-loop \
  --kind other --summary x 2>&1 >/dev/null)" || rc=$?
assert_eq "a claim that fails without a name collision exits non-zero" "1" "$rc"
assert_contains "a failed claim names the file" "$noclaim_err" "could not write"

newer_syntax='(declare|local|typeset|readonly)[[:space:]]+-[A-Za-z]*[An]|\$\{[A-Za-z_][^}]*(,|\^)\}|mapfile|readarray|EPOCH(REALTIME|SECONDS)|%\([^)]*\)T|&>>|\|&|coproc|;;&|\$\{[^}]*@[A-Za-z]\}'
assert_eq "the helper uses no syntax newer than Bash 3.2" "" "$(grep -nE "$newer_syntax" "$HELPER" || true)"
assert_eq "inherit_errexit is optional" "shopt -s inherit_errexit 2>/dev/null || true" "$(grep 'inherit_errexit' "$HELPER")"
cat >"$TEST_TMPDIR/no-inherit-errexit.env" <<'EOF'
shopt() {
  [[ "$*" != *inherit_errexit* ]] || return 1
  builtin shopt "$@"
}
EOF
OLD_BASH_HELPER=(env "BASH_ENV=$TEST_TMPDIR/no-inherit-errexit.env" bash "$HELPER")
OLD_REPO="$TEST_TMPDIR/old-bash-repo"
mkdir -p "$OLD_REPO"
git -C "$OLD_REPO" init -q
old_out="$("${OLD_BASH_HELPER[@]}" --root "$OLD_REPO" --lane work-loop --kind other --summary "old bash" --bridge-findings-buffer)" || old_out=/dev/null
assert_eq "without inherit_errexit an append still writes its record" "old bash" "$(jq -r '.problems[0].summary' "$old_out")"
assert_eq "without inherit_errexit read returns it" "old bash" "$("${OLD_BASH_HELPER[@]}" read --root "$OLD_REPO" | jq -r '.summary')"
old_count() { find "$OLD_REPO/.claude/lane-problems" -name '*.json' | wc -l | tr -d ' '; }
for tool in mktemp flock; do
  mkdir -p "$TEST_TMPDIR/broken-$tool"
  printf '#!/usr/bin/env bash\nexit 1\n' >"$TEST_TMPDIR/broken-$tool/$tool"
  chmod +x "$TEST_TMPDIR/broken-$tool/$tool"
  before="$(old_count)"
  rc=0
  PATH="$TEST_TMPDIR/broken-$tool:$PATH" "${OLD_BASH_HELPER[@]}" --root "$OLD_REPO" --lane work-loop --kind other --summary x \
    >/dev/null 2>&1 || rc=$?
  assert_eq "without inherit_errexit a failed $tool fails the append" "1" "$rc"
  assert_eq "a failed $tool leaves no record" "$before" "$(old_count)"
  assert_eq "a failed $tool leaves no temporary file" "0" "$(temp_files "$OLD_REPO")"
done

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
