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
  if ! jq -e . "$exp" >/dev/null 2>&1; then
    MALFORMED+=("$id")
    echo "score-golden.sh: $exp is not valid JSON; case excluded" >&2
    continue
  fi
  EXPECTED_PARTS+=("$(jq -c --arg id "$id" '{($id): .}' "$exp")")
done < <(find "$GOLDEN" -mindepth 1 -maxdepth 1 -type d 2>/dev/null | LC_ALL=C sort)

if [[ "${#EXPECTED_PARTS[@]}" -eq 0 ]]; then
  echo "score-golden.sh: no case directory under $GOLDEN carries a readable expected.json" >&2
  exit 3
fi

MALFORMED_JSON="$(printf '%s\n' ${MALFORMED[@]+"${MALFORMED[@]}"} | jq -R -s 'split("\n") | map(select(. != ""))')"

printf '%s\n' "${EXPECTED_PARTS[@]}" | jq -n \
  --arg golden "$GOLDEN" \
  --argjson malformed "$MALFORMED_JSON" \
  --slurpfile actual "$ACTUAL" \
  --argjson gates "{\"fix_precision_bar\": $FIX_PRECISION_BAR, \"report_recall_floor\": $REPORT_RECALL_FLOOR, \"min_n_per_class\": $MIN_N_PER_CLASS}" -f "$SCRIPT_DIR/score-golden.jq"
