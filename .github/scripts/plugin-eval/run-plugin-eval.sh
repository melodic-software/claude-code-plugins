#!/usr/bin/env bash
set -euo pipefail

MAX_COST="${MAX_COST:-}"
EVAL_MODEL="${EVAL_MODEL:-}"
EVAL_JUDGE_MODEL="${EVAL_JUDGE_MODEL:-}"
DISPATCH="${DISPATCH:-}"
EFFORT="${EFFORT:-}"
JUDGE_MODEL="${JUDGE_MODEL:-}"
CALIBRATE="${CALIBRATE:-}"
PROBES="${PROBES:-}"
RUNS="${RUNS:-}"
ALLOW_TOOLS="${ALLOW_TOOLS:-}"
TAGS="${TAGS:-}"
CASE="${CASE:-}"
CASES="${CASES:-}"
REAL_SERVERS="${REAL_SERVERS:-}"
ABLATION="${ABLATION:-}"
SUITES="${SUITES:-}"
OUT="${OUT:-}"

if [[ -n "${LANE_API_KEY:-}" ]]; then
  export ANTHROPIC_API_KEY="$LANE_API_KEY"
fi
unset LANE_API_KEY
if [[ -z "${CLAUDE_CODE_OAUTH_TOKEN:-}" ]]; then
  unset CLAUDE_CODE_OAUTH_TOKEN
fi
# Not under /tmp: with CLAUDE_CODE_SUBPROCESS_ENV_SCRUB=1 a TMPDIR there broke every eval Bash call
# (read-only file system, Claude Code 2.1.296): https://github.com/melodic-software/claude-code-plugins/pull/12643
export TMPDIR="$HOME/.ev"
mkdir -p "$TMPDIR"
if ! [[ $MAX_COST =~ ^[1-9][0-9]*$ ]] || ((MAX_COST > 12)); then
  echo "::error::max-cost-usd must be a whole number from 1 to 12"
  exit 1
fi
judge_override=""
if [[ "$DISPATCH" == true ]]; then
  judge_override="$JUDGE_MODEL"
  case "$EFFORT" in
    "") ;;
    low | medium | high | xhigh | max) export CLAUDE_CODE_EFFORT_LEVEL="$EFFORT" ;;
    *)
      echo "::error::effort must be empty or one of low, medium, high, xhigh, max"
      exit 1
      ;;
  esac
fi
args=(
  --trust-plugin
  --no-publish
  --model "$EVAL_MODEL"
  --max-cost-usd "$MAX_COST"
  --keep-temp
)
ablation="${ABLATION:-none}"
case "$ablation" in
  none | with-without) ;;
  *)
    echo "::error::ablation must be none or with-without"
    exit 1
    ;;
esac
calibrate=false
if [[ "$DISPATCH" == true && "$CALIBRATE" == true ]]; then
  calibrate=true
  if [[ "$ablation" != none ]]; then
    echo "::error::calibrate mode runs --ablation none, since the generated suite has no plugin to ablate"
    exit 1
  fi
  args+=(--threshold 0)
fi
if [[ "$DISPATCH" == true ]]; then
  if ! [[ $RUNS =~ ^[1-9][0-9]*$ ]]; then
    echo "::error::runs must be a positive integer"
    exit 1
  fi
  IFS=, read -ra tool_list <<<"$ALLOW_TOOLS"
  read -ra tag_list <<<"$TAGS"
  read -ra cases <<<"$CASES"
  if [[ -n "$CASE" ]] && [[ "${#cases[@]}" -gt 0 ]]; then
    echo "::error::case and cases cannot both be set"
    exit 1
  fi
  for value in "${tool_list[@]}" "${tag_list[@]}" "$CASE"; do
    case "$value" in
      -*)
        echo "::error::a case, tag or tool must not start with -"
        exit 1
        ;;
      *) ;;
    esac
  done
  args+=(--scaffold --runs "$RUNS")
  if [[ "$REAL_SERVERS" == true ]]; then
    args+=(--allow-real-servers)
  fi
  if [[ "${#tool_list[@]}" -gt 0 ]]; then
    args+=(--allow-tools "${tool_list[@]}")
  fi
  if [[ "$PROBES" == true ]]; then
    args+=(--disallow-tools Read Glob Grep Agent)
  fi
  if [[ "${#tag_list[@]}" -gt 0 && "$calibrate" == false ]]; then
    args+=(--tag "${tag_list[@]}")
  fi
  if [[ -n "$CASE" && "$calibrate" == false ]]; then
    args+=(--case "$CASE")
  fi
fi
model_id="$(git -C "$(dirname "${BASH_SOURCE[0]}")" rev-parse --show-toplevel)/plugins/evals/skills/plugin-eval/scripts/model_id.py"
declare -A judges=()
while IFS=$'\t' read -r dir eval_dir; do
  [[ -n "$dir" ]] || continue
  judge_model="${judge_override:-$EVAL_JUDGE_MODEL}"
  if [[ -z "$judge_override" && -f "$dir/$eval_dir/judge-model" ]]; then
    judge_model="$(<"$dir/$eval_dir/judge-model")"
    judge_model=$(env -u ANTHROPIC_API_KEY -u CLAUDE_CODE_OAUTH_TOKEN python3 -I "$model_id" "${judge_model%$'\r'}")
  fi
  if [[ "$calibrate" == false && "${judge_model%%-[0-9]*}" == "${EVAL_MODEL%%-[0-9]*}" ]]; then
    echo "::warning::the judge $judge_model of $dir is of the same family as the tested model $EVAL_MODEL, so rest no decision on its judged scores"
  fi
  judges["$dir/$eval_dir"]="$judge_model"
done <<<"$SUITES"
while IFS=$'\t' read -r dir eval_dir; do
  [[ -n "$dir" ]] || continue
  out="$OUT/$(basename "$dir")"
  mkdir -p "$out"
  judge_model="${judges["$dir/$eval_dir"]}"
  target="$dir"
  suite="$eval_dir"
  suite_ablation="$ablation"
  if [[ -s "$dir.siblings" ]]; then
    target="$(dirname "$dir")"
    suite="$(basename "$dir")/$eval_dir"
    if [[ "$ablation" != none ]]; then
      echo "::notice::a case in $suite loads a sibling plugin, so the whole run, case and tag filters included, goes from $target with --ablation none; to keep with-without, name the other cases in cases"
      suite_ablation=none
    fi
  fi
  echo "== claude plugin eval $target --eval-dir $suite (model=$EVAL_MODEL judge=$judge_model effort=${CLAUDE_CODE_EFFORT_LEVEL:-default})"
  status=0
  if [[ "$DISPATCH" == true ]]; then
    claude plugin eval "$target" --eval-dir "$suite" --output-dir "$out" --json "$out/results.json" --judge-model "$judge_model" "${args[@]}" --ablation "$suite_ablation" || status=$?
  else
    claude plugin eval "$target" --eval-dir "$suite" --output-dir "$out" --json "$out/results.json" --judge-model "$judge_model" "${args[@]}" --ablation "$suite_ablation" >"$out/console.log" 2>&1 || status=$?
  fi
  echo "exit $status" >"$out/exit-code"
  printf '%s\n' "$judge_model" >"$out/judge-model"
  printf '%s\n' "${CLAUDE_CODE_EFFORT_LEVEL:-unset}" >"$out/effort"
done <<<"$SUITES"
