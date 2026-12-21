#!/usr/bin/env bash
# test-scope: plugins/developer-experience/evals/sources/harness/run-cell.sh
# fixture-isolation-scope: run-cell.sh initializes git repos inside EVAL_RUNS_DIR
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_COMMON_DIR GIT_PREFIX GIT_OBJECT_DIRECTORY GIT_CONFIG
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ORIG_RUN_CELL="$SCRIPT_DIR/run-cell.sh"
ORIG_SCENARIOS="$SCRIPT_DIR/scenarios.sh"

FAILED=0
CASES=0

pass() {
  CASES=$((CASES + 1))
  printf 'PASS: %s\n' "$1"
}

fail() {
  CASES=$((CASES + 1))
  FAILED=$((FAILED + 1))
  printf 'FAIL: %s\n  expected: %s\n  actual:   %s\n' "$1" "$2" "$3"
}

assert_eq() {
  if [[ "$2" == "$3" ]]; then pass "$1"; else fail "$1" "$2" "$3"; fi
}

assert_contains() {
  if [[ "$2" == *"$3"* ]]; then pass "$1"; else fail "$1" "contains: $3" "$2"; fi
}

assert_not_contains() {
  if [[ "$2" != *"$3"* ]]; then pass "$1"; else fail "$1" "does NOT contain: $3" "$2"; fi
}

SANDBOX="$(mktemp -d)"
trap 'rm -rf "$SANDBOX"' EXIT

FAKE_REPO="$SANDBOX/repo"
HARNESS="$FAKE_REPO/plugins/developer-experience/evals/sources/harness"
FIXTURE_DIR="$FAKE_REPO/plugins/developer-experience/evals/sources/fixtures/brackenfold/bare"
mkdir -p "$FAKE_REPO/.claude-plugin" "$HARNESS" "$FIXTURE_DIR" "$SANDBOX/bin" "$SANDBOX/home"
printf '{}\n' >"$FAKE_REPO/.claude-plugin/marketplace.json"
cp "$ORIG_RUN_CELL" "$HARNESS/run-cell.sh"
cp "$ORIG_SCENARIOS" "$HARNESS/scenarios.sh"
chmod +x "$HARNESS/run-cell.sh"
printf '# brackenfold\n' >"$FIXTURE_DIR/README.md"

STUB_ARGS="$SANDBOX/claude.args"
STUB_ENV="$SANDBOX/claude.env"
STREAM_FIXTURE="$SCRIPT_DIR/test-fixtures/stream-json-turn.jsonl"
cat >"$SANDBOX/bin/claude" <<EOF
#!/usr/bin/env bash
if [[ "\${1:-}" == "--version" ]]; then
  printf '2.1.353 (Claude Code)\n'
  exit 0
fi
printf '%s\n' "\$@" >"$STUB_ARGS"
printf 'CLAUDE_CODE_EFFORT_LEVEL=%s\n' "\${CLAUDE_CODE_EFFORT_LEVEL-<unset>}" >"$STUB_ENV"
cat "$STREAM_FIXTURE"
EOF
chmod +x "$SANDBOX/bin/claude"

run_cell() {
  HOME="$SANDBOX/home" \
    PATH="$SANDBOX/bin:$PATH" \
    EVAL_RUNS_DIR="$SANDBOX/runs" \
    EVAL_RESULTS_DIR="$SANDBOX/results" \
    bash "$HARNESS/run-cell.sh" "$@"
}

help_out="$(run_cell --help 2>&1)"
assert_eq "--help exits 0" "0" "$?"
assert_contains "--help documents --effort" "$help_out" "--effort"

run_cell --scenario S3 --arm A0 --model opus --run 1 --budget 1 --effort >/dev/null 2>&1
assert_eq "--effort with no value exits 2" "2" "$?"

run_cell --scenario S3 --arm A0 --model opus --run 1 --budget 1 --effort turbo >/dev/null 2>&1
assert_eq "--effort with invalid level exits 2" "2" "$?"

dry_default="$(run_cell --scenario S3 --arm A0 --model opus --run 1 --budget 1 --dry-run --replace 2>&1)"
assert_eq "dry-run without --effort exits 0" "0" "$?"
assert_not_contains "dry-run without --effort does not pass --effort to claude" "$dry_default" "--effort"

dry_med="$(run_cell --scenario S3 --arm A0 --model opus --run 1 --budget 1 --effort medium --dry-run --replace 2>&1)"
assert_eq "dry-run with --effort medium exits 0" "0" "$?"
assert_contains "dry-run with --effort passes --effort medium" "$dry_med" "--effort medium"

rm -f "$STUB_ARGS" "$STUB_ENV"
out="$(CLAUDE_CODE_EFFORT_LEVEL=high run_cell --scenario S3 --arm A0 --model opus --run 1 --budget 1 --replace 2>&1)"
assert_eq "default run exits 0 (out: $out)" "0" "$?"
assert_not_contains "default run does not pass --effort to claude" "$(cat "$STUB_ARGS")" "--effort"
assert_eq "default run strips parent CLAUDE_CODE_EFFORT_LEVEL" "CLAUDE_CODE_EFFORT_LEVEL=<unset>" "$(cat "$STUB_ENV")"
meta_default="$SANDBOX/results/S3/A0/opus/run-1/meta.json"
assert_eq "default run records effort=unset in meta.json" "unset" "$(jq -r '.effort // "MISSING"' "$meta_default")"
assert_eq "default run records cli_version in meta.json" "2.1.353 (Claude Code)" "$(jq -r '.cli_version // "MISSING"' "$meta_default")"
assert_eq "default run records model_id in meta.json" "claude-opus-5-5" "$(jq -r '.model_id // "MISSING"' "$meta_default")"

rm -f "$STUB_ARGS" "$STUB_ENV"
out="$(run_cell --scenario S3 --arm A0 --model opus --run 2 --budget 1 --effort high --replace 2>&1)"
assert_eq "explicit --effort run exits 0 (out: $out)" "0" "$?"
assert_contains "explicit --effort passes --effort high to claude" "$(cat "$STUB_ARGS")" $'--effort\nhigh'
meta_high="$SANDBOX/results/S3/A0/opus/run-2/meta.json"
assert_eq "explicit --effort records effort=high in meta.json" "high" "$(jq -r '.effort // "MISSING"' "$meta_high")"
assert_eq "explicit --effort records cli_version in meta.json" "2.1.353 (Claude Code)" "$(jq -r '.cli_version // "MISSING"' "$meta_high")"

for lvl in low medium high xhigh max; do
  run_cell --scenario S3 --arm A0 --model opus --run 3 --budget 1 --effort "$lvl" --dry-run --replace >/dev/null 2>&1
  assert_eq "--effort $lvl accepted" "0" "$?"
done

printf '%d case(s), %d failure(s)\n' "$CASES" "$FAILED"
((FAILED == 0))
