#!/usr/bin/env bash
set -uo pipefail

unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCORE="$SCRIPT_DIR/score-golden.sh"
TEST_TMPDIR="$(mktemp -d)" || exit 2
trap 'rm -rf "$TEST_TMPDIR"' EXIT

if ! command -v jq >/dev/null 2>&1; then
  echo "SKIP: jq not installed (this suite reads the script's JSON product)" >&2
  exit 0
fi
if ! command -v git >/dev/null 2>&1; then
  echo "SKIP: git not installed (this suite builds real repositories)" >&2
  exit 0
fi

export HOME="$TEST_TMPDIR/home"
export CLAUDE_PROJECT_DIR="$TEST_TMPDIR/noconfig"
mkdir -p "$HOME" "$CLAUDE_PROJECT_DIR"

# shellcheck source=plugins/attribution/lib/test-helpers.sh
source "${SCRIPT_DIR%/*/*/*}/lib/test-helpers.sh"

GOLDEN="$TEST_TMPDIR/golden"

case_dir() {
  mkdir -p "$GOLDEN/$1"
  printf '%s\n' "# case $1" >"$GOLDEN/$1/case.md"
  printf '%s\n' "$2" >"$GOLDEN/$1/expected.json"
}

case_dir c1-hit '{"findings": [{"class": "verbatim", "tier": "fingerprint-confirmed",
  "span": {"start_line": 10, "end_line": 20}}], "negatives": false, "notes": "clean hit"}'
case_dir c2-missed '{"findings": [{"class": "verbatim", "tier": "fingerprint-confirmed",
  "span": {"start_line": 5, "end_line": 9}}], "negatives": false, "notes": "run found nothing"}'
case_dir c3-negative-clean '{"findings": [], "negatives": true, "notes": "hard negative, not flagged"}'
case_dir c4-negative-flagged '{"findings": [], "negatives": true, "notes": "hard negative, flagged"}'
case_dir c5-wrong-class '{"findings": [{"class": "near-verbatim",
  "span": {"start_line": 1, "end_line": 10}}], "negatives": false, "notes": "class mismatch"}'
case_dir c6-disjoint-span '{"findings": [{"class": "verbatim",
  "span": {"start_line": 100, "end_line": 110}}], "negatives": false, "notes": "span mismatch"}'
case_dir c7-not-run '{"findings": [{"class": "verbatim",
  "span": {"start_line": 1, "end_line": 5}}], "negatives": false, "notes": "never scored"}'

ACTUAL="$TEST_TMPDIR/actual.json"
printf '%s\n' '{
  "cases_run": ["c1-hit", "c2-missed", "c3-negative-clean", "c4-negative-flagged",
                "c5-wrong-class", "c6-disjoint-span"],
  "findings": [
    {"case": "c1-hit", "class": "verbatim", "tier": "fingerprint-confirmed",
     "span": {"start_line": 12, "end_line": 18}},
    {"case": "c4-negative-flagged", "class": "verbatim",
     "span": {"start_line": 1, "end_line": 3}},
    {"case": "c5-wrong-class", "class": "paraphrase",
     "span": {"start_line": 1, "end_line": 10}},
    {"case": "c6-disjoint-span", "class": "verbatim",
     "span": {"start_line": 1, "end_line": 5}}
  ]
}' >"$ACTUAL"

run() { bash "$SCORE" "$@"; }
assert_verdict() {
  assert_eq "$1" \
    "$(jq -r --arg case "$2" '.by_case[] | select(.case == $case) | .verdict' <<<"$OUT")" "$3"
}

OUT="$(run --help 2>&1)"
assert_exit "--help exits 0" "$?" "0"
assert_contains "--help names the script" "$OUT" "score-golden.sh"

run --nope >/dev/null 2>&1
assert_exit "unknown argument exits 2" "$?" "2"

run --golden "$GOLDEN" >/dev/null 2>&1
assert_exit "a missing --actual exits 2" "$?" "2"

run --actual "$ACTUAL" >/dev/null 2>&1
assert_exit "a missing --golden exits 2" "$?" "2"

run --golden "$TEST_TMPDIR/absent" --actual "$ACTUAL" >/dev/null 2>&1
assert_exit "a nonexistent golden directory exits 2" "$?" "2"

run --golden "$GOLDEN" --actual "$TEST_TMPDIR/absent.json" >/dev/null 2>&1
assert_exit "a nonexistent actual file exits 2" "$?" "2"

mkdir -p "$TEST_TMPDIR/emptygolden"
run --golden "$TEST_TMPDIR/emptygolden" --actual "$ACTUAL" >/dev/null 2>&1
assert_exit "a golden directory with no cases exits 3" "$?" "3"

OUT="$(run --golden "$GOLDEN" --actual "$ACTUAL" 2>/dev/null)"
assert_exit "a clean run exits 0" "$?" "0"

echo "$OUT" | jq -e . >/dev/null 2>&1
assert_exit "stdout is valid JSON" "$?" "0"

assert_json "every golden case is accounted for" "$OUT" '.cases' "7"
assert_json "a matching finding is a true positive" "$OUT" '.overall.tp' "1"
assert_json "a positive case with no matching finding is a false negative" "$OUT" '.overall.fn' "3"
assert_json "a finding matching nothing expected is a false positive" "$OUT" '.overall.fp' "3"
assert_json "a clean hard negative is a true negative" "$OUT" '.overall.tn' "1"

assert_json "precision is tp over tp plus fp" "$OUT" '.overall.precision' "0.25"
assert_json "recall is tp over tp plus fn" "$OUT" '.overall.recall' "0.25"
assert_json "the scored total excludes the unscored case" "$OUT" '.overall.scored' "6"

assert_verdict "an overlapping span on the right class matches" c1-hit "tp"
assert_verdict "a class mismatch does not match" c5-wrong-class "fn+fp"
assert_verdict "a disjoint span does not match" c6-disjoint-span "fn+fp"
assert_verdict "a flagged hard negative is a false positive" c4-negative-flagged "fp"

assert_eq "a case the run never scored is declined" \
  "$(echo "$OUT" | jq -r '[.declined[] | select(.cases[] == "c7-not-run")] | length')" "1"
assert_contains "the decline states why" \
  "$(echo "$OUT" | jq -r '.declined[].reason')" "not scored"
assert_json "a declined case is not counted as a miss" "$OUT" '.overall.tp + .overall.fn + .overall.tn' "5"

NOCOV="$TEST_TMPDIR/nocov.json"
jq 'del(.cases_run)' "$ACTUAL" >"$NOCOV"
NC="$(run --golden "$GOLDEN" --actual "$NOCOV" 2>/dev/null)"
assert_json "an undeclared coverage list is reported, not assumed away" "$NC" '.coverage_declared' "false"
assert_json "without a coverage list every case is scored" "$NC" '.overall.scored' "7"

STRAY="$TEST_TMPDIR/stray.json"
printf '%s\n' '{"cases_run": ["ghost"], "findings": [{"case": "ghost", "class": "verbatim"}]}' >"$STRAY"
ST="$(run --golden "$GOLDEN" --actual "$STRAY" 2>/dev/null)"
assert_contains "a finding for an unknown case is declined with a reason" \
  "$(echo "$ST" | jq -r '.declined[].reason')" "not in the golden set"

STREAM_GOLDEN="$TEST_TMPDIR/streamgolden"
mkdir -p "$STREAM_GOLDEN"/{a,b}
printf '%s\n' '{"findings": []}' >"$STREAM_GOLDEN/a/expected.json"
printf '%s\n' 'false' '{"findings": []}' >"$STREAM_GOLDEN/b/expected.json"
SG="$(run --golden "$STREAM_GOLDEN" --actual "$STRAY" 2>/dev/null)"
assert_exit "an expected.json holding false before its object exits 0" "$?" "0"
assert_json "and its case is counted" "$SG" '.cases' "2"

assert_json "cases stratify by their expected class" "$OUT" '.by_class[] | select(.class == "verbatim") | .n' "3"
assert_json "hard negatives stratify as their own class" "$OUT" '.by_class[] | select(.class == "negative") | .n' "2"
assert_json "a class carries its own tally" "$OUT" '.by_class[] | select(.class == "verbatim") | .tp' "1"

assert_eq "the gate defaults are the plan's values" \
  "$(echo "$OUT" | jq -r '"\(.gates.fix_precision_bar)/\(.gates.report_recall_floor)/\(.gates.min_n_per_class)"')" \
  "0.95/0.8/10"
assert_contains "a class below min n ships report-only" \
  "$(echo "$OUT" | jq -r '.by_class[] | select(.class == "verbatim") | .gate')" "report-only"

CONV="$CLAUDE_PROJECT_DIR/docs/conventions"
mkdir -p "$CONV"
git init -q "$CLAUDE_PROJECT_DIR" >/dev/null 2>&1
printf '%s\n' 'gates:' '  min_n_per_class: 2' '  fix_precision_bar: 0.1' '  report_recall_floor: 0.1' \
  >"$CONV/attribution.yaml"
CFG="$(run --golden "$GOLDEN" --actual "$ACTUAL" 2>/dev/null)"
assert_json "config lowers the minimum n" "$CFG" '.gates.min_n_per_class' "2"
assert_contains "a class at or above min n binds" \
  "$(echo "$CFG" | jq -r '.by_class[] | select(.class == "verbatim") | .gate')" "binding"
assert_eq "a class is measured against the configured bar" \
  "$(echo "$CFG" | jq -r '.by_class[] | select(.class == "verbatim") | .meets_precision_bar')" "true"
rm -f "$CONV/attribution.yaml"

OUT_SC="$(run --show-config 2>&1)"
assert_exit "--show-config exits 0" "$?" "0"
assert_contains "--show-config prints the gates" "$OUT_SC" "fix_precision_bar"
assert_contains "an unset gate is attributed to the defaults" "$OUT_SC" "gates.min_n_per_class=10 (bundled default)"

printf '%s\n' 'gates:' '  min_n_per_class: 3' >"$CONV/attribution.yaml"
OUT_SC="$(run --show-config 2>&1)"
assert_contains "a YAML gate names its layer" "$OUT_SC" \
  "gates.min_n_per_class=3 (from $CONV/attribution.yaml)"
rm -rf "$CLAUDE_PROJECT_DIR/docs"

NOFIND="$TEST_TMPDIR/nofind.json"
printf '%s\n' '{"cases_run": ["c3-negative-clean"], "findings": []}' >"$NOFIND"
NF_OUT="$(run --golden "$GOLDEN" --actual "$NOFIND" 2>/dev/null)"
echo "$NF_OUT" | jq -e . >/dev/null 2>&1
assert_exit "a run with no findings at all stays valid JSON" "$?" "0"
assert_json "precision is null rather than a divide by zero" "$NF_OUT" '.overall.precision' "null"

assert_eq "repeat runs produce identical output" "$OUT" \
  "$(run --golden "$GOLDEN" --actual "$ACTUAL" 2>/dev/null)"

LARGE_GOLDEN="$TEST_TMPDIR/large-golden"
mkdir -p "$LARGE_GOLDEN"/{a,b}
jq -n '{findings: [], negatives: true, notes: ("x" * 100000)}' | tee "$LARGE_GOLDEN/a/expected.json" >"$LARGE_GOLDEN/b/expected.json"
assert_eq "a golden set longer than one command-line argument may be is scored" \
  "$(run --golden "$LARGE_GOLDEN" --actual "$NOFIND" 2>/dev/null | jq -r '.cases')" "2"

finish
