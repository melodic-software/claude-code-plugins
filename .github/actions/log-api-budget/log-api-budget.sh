#!/usr/bin/env bash
set -uo pipefail

GITHUB_ACTION_PATH="${GITHUB_ACTION_PATH:-}"
GITHUB_STEP_SUMMARY="${GITHUB_STEP_SUMMARY:-}"
GITHUB_OUTPUT="${GITHUB_OUTPUT:-}"
TOKENS="${TOKENS:-}"
OUTSIDE="${OUTSIDE:-}"

# shellcheck source=api-budget.bash
. "$GITHUB_ACTION_PATH/api-budget.bash" || exit 0

emit() {
  [[ -n $1 ]] || return 0
  printf '%s\n' "$1"
  # shellcheck disable=SC2001 # multi-line anchor replaces each line prefix
  sed "s/^::notice title=$2::/$3/" <<<"$1" >>"$GITHUB_STEP_SUMMARY"
}

emit "$(api_budget_emit_stops)" api-stop 'api-stop '
costs=()
counts=()
names=()
budget=()
for name in $TOKENS; do
  if [[ ! $name =~ ^[a-z][a-z0-9-]{0,39}$ ]]; then
    echo "::warning::api-budget: skipped a token name that is not lower-case kebab case"
    continue
  fi
  names+=("$name")
  calls=$(api_budget_emit_calls "$name")
  printf '%s\n' "$calls"
  echo "api-calls ${calls#*title=api-calls::}" >>"$GITHUB_STEP_SUMMARY"
  n=${calls#*title=api-calls::"$name"=}
  n=${n%% *}
  [[ $n =~ ^[0-9]+$ ]] || n=unknown
  counts+=("$name-calls=$n")
  budget_lines=$(api_budget_emit "$name")
  [[ -n $budget_lines ]] || continue
  budget+=("$budget_lines")
  cost=${budget_lines##*cost=}
  costs+=("$name-cost=${cost/na/unknown}")
done

outside=()
for step in $OUTSIDE; do
  if [[ ! $step =~ ^[A-Za-z0-9._/:-]{1,80}$ ]]; then
    echo "::warning::api-budget: skipped an outside step name with other characters"
    continue
  fi
  outside+=("$step")
done
((${#outside[@]} == 0)) || emit "::notice title=api-uncounted::github-token ${outside[*]}" api-uncounted 'api-uncounted '
emit "$(api_budget_emit_routes "${names[@]}")" api-routes 'api-routes '
emit "$(api_budget_emit_content)" api-budget 'api-budget: '
for budget_lines in "${budget[@]}"; do
  emit "$budget_lines" api-budget 'api-budget: '
done
((${#counts[@]} == 0)) || echo "calls=${counts[*]}" >>"$GITHUB_OUTPUT"
if ((${#costs[@]} > 0)); then
  echo "${costs[*]}" >>"$GITHUB_STEP_SUMMARY"
  echo "costs=${costs[*]}" >>"$GITHUB_OUTPUT"
fi
exit 0
