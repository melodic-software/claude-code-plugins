#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib.sh
source "$SCRIPT_DIR/lib.sh"

GOLDEN=""
ACTUAL=""
SHOW_CONFIG=0

usage() {
  cat <<'EOF'
score-golden.sh — case-level precision/recall over the golden set.

Usage:
  score-golden.sh --golden DIR --actual FILE [--show-config]

  --golden DIR   the golden-set root; one directory per case, each holding
                 expected.json ({findings, negatives, notes})
  --actual FILE  the run's product: {cases_run: [...], findings: [{case, class,
                 tier, span}]}. Without cases_run every case is scored and
                 coverage_declared reports false.
  --show-config  print the effective gate config per layer, then exit

Output: JSON on stdout — {golden, cases, coverage_declared, gates, overall,
by_class, by_case, declined}. Diagnostics go to stderr.
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --golden)
      require_opt_value "score-golden.sh" "$@"
      GOLDEN="$2"
      shift 2
      ;;
    --actual)
      require_opt_value "score-golden.sh" "$@"
      ACTUAL="$2"
      shift 2
      ;;
    --show-config)
      SHOW_CONFIG=1
      shift
      ;;
    --help | -h)
      usage
      exit 0
      ;;
    *)
      echo "score-golden.sh: unknown argument: $1" >&2
      usage >&2
      exit 2
      ;;
  esac
done

command -v jq >/dev/null 2>&1 || {
  echo "score-golden.sh: jq is required" >&2
  exit 4
}

REPO_ROOT="$(git rev-parse --show-toplevel 2>/dev/null || pwd)"
CONFIG_ROOT="${CLAUDE_PROJECT_DIR:-$REPO_ROOT}"

cfg_layers_init "$CONFIG_ROOT"

NUM='^[0-9]+(\.[0-9]+)?$'
FIX_PRECISION_BAR="" REPORT_RECALL_FLOOR="" MIN_N_PER_CLASS=""
cfg_scalar FIX_PRECISION_BAR gates.fix_precision_bar "$NUM" 0.95
FIX_PRECISION_BAR_FROM="$CFG_SOURCE"
cfg_scalar REPORT_RECALL_FLOOR gates.report_recall_floor "$NUM" 0.8
REPORT_RECALL_FLOOR_FROM="$CFG_SOURCE"
cfg_scalar MIN_N_PER_CLASS gates.min_n_per_class "$NUM" 10
MIN_N_PER_CLASS_FROM="$CFG_SOURCE"

if [[ "$SHOW_CONFIG" -eq 1 ]]; then
  cfg_layers_print
  echo "Effective: gates.fix_precision_bar=$FIX_PRECISION_BAR $(cfg_from_label "$FIX_PRECISION_BAR_FROM")"
  echo "Effective: gates.report_recall_floor=$REPORT_RECALL_FLOOR $(cfg_from_label "$REPORT_RECALL_FLOOR_FROM")"
  echo "Effective: gates.min_n_per_class=$MIN_N_PER_CLASS $(cfg_from_label "$MIN_N_PER_CLASS_FROM")"
  exit 0
fi

[[ -n "$GOLDEN" && -n "$ACTUAL" ]] || {
  echo "score-golden.sh: --golden and --actual are both required" >&2
  usage >&2
  exit 2
}
[[ -d "$GOLDEN" ]] || {
  echo "score-golden.sh: not a directory: $GOLDEN" >&2
  exit 2
}
[[ -f "$ACTUAL" ]] || {
  echo "score-golden.sh: not a readable file: $ACTUAL" >&2
  exit 2
}
jq -e . "$ACTUAL" >/dev/null 2>&1 || {
  echo "score-golden.sh: --actual is not valid JSON: $ACTUAL" >&2
  exit 2
}

EXPECTED_PARTS=()
MALFORMED=()
while IFS= read -r dir; do
  [[ -n "$dir" ]] || continue
  id="${dir##*/}"
  exp="$dir/expected.json"
  [[ -f "$exp" ]] || continue
  if ! part="$(jq -ce --arg id "$id" 'if . then {($id): .} else . end' "$exp" 2>/dev/null)"; then
    MALFORMED+=("$id")
    echo "score-golden.sh: $exp is not valid JSON; case excluded" >&2
    continue
  fi
  EXPECTED_PARTS+=("$part")
done < <(find "$GOLDEN" -mindepth 1 -maxdepth 1 -type d 2>/dev/null | LC_ALL=C sort)

if [[ "${#EXPECTED_PARTS[@]}" -eq 0 ]]; then
  echo "score-golden.sh: no case directory under $GOLDEN carries a readable expected.json" >&2
  exit 3
fi

EXPECTED_JSON="$(printf '%s\n' "${EXPECTED_PARTS[@]}" | jq -s 'add // {}')"
MALFORMED_JSON="$(printf '%s\n' ${MALFORMED[@]+"${MALFORMED[@]}"} | jq -R -s 'split("\n") | map(select(. != ""))')"

jq -n \
  --arg golden "$GOLDEN" \
  --argjson expected "$EXPECTED_JSON" \
  --argjson malformed "$MALFORMED_JSON" \
  --slurpfile actual "$ACTUAL" \
  --argjson gates "{\"fix_precision_bar\": $FIX_PRECISION_BAR, \"report_recall_floor\": $REPORT_RECALL_FLOOR, \"min_n_per_class\": $MIN_N_PER_CLASS}" '

# Spans overlap when neither is missing and the intervals touch. A missing span
# on either side means the expectation is case-level, so class equality decides.
def overlaps($e; $a):
  ($e.span.start_line) as $es | (($e.span.end_line) // ($e.span.start_line)) as $ee
  | ($a.span.start_line) as $as | (($a.span.end_line) // ($a.span.start_line)) as $ae
  | if $es == null or $as == null then true else ($es <= $ae) and ($as <= $ee) end;

def matched($e; $a): ($e.class == $a.class) and overlaps($e; $a);

# Does any expectation for this case match the actual finding in `.`? The hit and
# miss readings are this one question and its complement.
def has_match($ef): . as $a | [$ef[] | select(matched(.; $a))] | length > 0;

# Sum one confusion-matrix cell over a list of cases. An empty list is 0, never
# null, so an unpopulated class still reports a number.
def tally($k): [.[] | .[$k]] | add // 0;

def ratio($n; $d): if $d == 0 then null else ($n / $d) end;

def confusion:
  {tp: tally("tp"), fp: tally("fp"), fn: tally("fn"), tn: tally("tn")}
  | . + {precision: ratio(.tp; .tp + .fp), recall: ratio(.tp; .tp + .fn)};

def declined_group($reason; $cases):
  if ($cases | length) > 0 then {reason: $reason, count: ($cases | length), cases: $cases} else empty end;

($actual[0] // {}) as $act
| ($act.findings // []) as $af
| ($act.cases_run // null) as $run
| ($run != null) as $covdecl
| ($af | map(select(.case != null)) | group_by(.case)
        | map({key: .[0].case, value: .}) | from_entries) as $byc
| ($expected | keys) as $ids

| [ $ids[]
    | . as $id
    | $expected[$id] as $e
    | (($e.findings) // []) as $ef
    | ((($e.negatives) == true) or (($ef | length) == 0)) as $isneg
    | (if $isneg then "negative" else ((($ef[0]).class) // "unclassified") end) as $cls
    | (($byc[$id]) // []) as $aa
    | (if $covdecl and ((($run | any(. == $id))) | not)
       then "declined" else "scored" end) as $state
    | ([$aa[] | select(has_match($ef))]) as $hit
    | ([$aa[] | select(has_match($ef) | not)]) as $miss
    | {
        case: $id,
        class: $cls,
        state: $state,
        tp: (if $state == "scored" and ($hit | length) > 0 then 1 else 0 end),
        fn: (if $state == "scored" and ($isneg | not) and ($hit | length) == 0 then 1 else 0 end),
        fp: (if $state == "scored" and ($miss | length) > 0 then 1 else 0 end),
        tn: (if $state == "scored" and $isneg and (($aa | length) == 0) then 1 else 0 end)
      }
    | . + { verdict: (
        if .state == "declined" then "declined"
        else (. as $c | ["tp", "fn", "fp", "tn"] | map(select($c[.] == 1)) | join("+"))
        end) }
  ] as $cases

| ([$cases[] | select(.state == "scored")]) as $scored

| ([$cases[] | select(.state == "declined") | .case]) as $notrun
| ([$af[] | .case // "(unnamed)"] | unique
   | map(. as $c | select(($ids | index($c)) == null))) as $stray

| {
    golden: $golden,
    cases: ($cases | length),
    coverage_declared: $covdecl,
    gates: $gates,
    overall: ({scored: ($scored | length)} + ($scored | confusion)),
    by_class: (
      $scored | group_by(.class) | map(
        length as $n
        | confusion as $m
        | {class: .[0].class, n: $n} + $m + {
            meets_precision_bar: (if $m.precision == null then null else ($m.precision >= $gates.fix_precision_bar) end),
            meets_recall_floor: (if $m.recall == null then null else ($m.recall >= $gates.report_recall_floor) end),
            gate: (if $n >= $gates.min_n_per_class
                   then "binding"
                   else "report-only (n=\($n) below min_n_per_class=\($gates.min_n_per_class))"
                   end)
          })
    ),
    by_case: $cases,
    declined: [
      declined_group("case not scored by this run (absent from cases_run)"; $notrun),
      declined_group("finding for a case not in the golden set"; $stray),
      declined_group("expected.json is not valid JSON"; $malformed)
    ]
  }
'
