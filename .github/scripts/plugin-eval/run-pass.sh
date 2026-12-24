#!/usr/bin/env bash
set -euo pipefail

MAX_COST="${MAX_COST:-}"
EVAL_MODEL="${EVAL_MODEL:-}"
EVAL_JUDGE_MODEL="${EVAL_JUDGE_MODEL:-}"
DIR="${DIR:-}"
TAGS="${TAGS:-}"
CASE="${CASE:-}"
ABLATION="${ABLATION:-}"
PROBES="${PROBES:-}"
if [[ "${RUNS:-}" != 5 ]]; then RUNS=3; fi
OUT="${OUT:-}"
RUNNER_TEMP="${RUNNER_TEMP:-}"

if ! [[ $MAX_COST =~ ^[1-9][0-9]*$ ]] || ((MAX_COST > 12)); then
  echo "::error::max-cost-usd must be a whole number from 1 to 12"
  exit 1
fi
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
mkdir -p "$TMPDIR" "$OUT"
args=(--trust-plugin --no-publish --model "$EVAL_MODEL" --judge-model "$EVAL_JUDGE_MODEL"
  --max-cost-usd "$MAX_COST" --runs "$RUNS" --scaffold --keep-temp)
read -ra tag_list <<<"$TAGS"
for value in "${tag_list[@]}" "$CASE"; do
  case "$value" in
    -*)
      echo "::error::a case or tag must not start with -"
      exit 1
      ;;
    *) ;;
  esac
done
if [[ "${#tag_list[@]}" -gt 0 ]]; then args+=(--tag "${tag_list[@]}"); fi
if [[ -n "$CASE" ]]; then args+=(--case "$CASE"); fi
case "$ABLATION" in
  "") ;;
  none) args+=(--ablation none) ;;
  *)
    echo "::error::ablation must be empty or none"
    exit 1
    ;;
esac
target="$DIR"
suite=evals-deterministic
if [[ "$PROBES" == true ]]; then
  args+=(--disallow-tools Read Glob Grep Agent)
  if [[ -s "$DIR.siblings" ]]; then
    target="$(dirname "$DIR")"
    suite="$(basename "$DIR")/$suite"
  fi
fi
status=0
claude plugin eval "$target" --eval-dir "$suite" --output-dir "$OUT/run" --json "$OUT/results.json" "${args[@]}" \
  >"$RUNNER_TEMP/console.log" 2>&1 || status=$?
printf '%s\n' "${CLAUDE_CODE_EFFORT_LEVEL:-unset}" >"$OUT/effort"
echo "claude plugin eval exited $status"
