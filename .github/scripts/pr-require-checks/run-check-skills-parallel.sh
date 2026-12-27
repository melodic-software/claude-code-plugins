#!/usr/bin/env bash
set -uo pipefail

hygiene_script="${SKILLS_HYGIENE_SCRIPT:-scripts/run-check-skills-hygiene.sh}"
run_skill_checker="${RUN_SKILL_CHECKER:-true}"
github_output="${GITHUB_OUTPUT:-}"

if [[ -f scripts/ensure-assembled-plugins.sh ]] &&
  bash scripts/ensure-assembled-plugins.sh --should-use; then
  bash scripts/ensure-assembled-plugins.sh --all >/dev/null || exit 2
  assembled_rel="$(bash scripts/ensure-assembled-plugins.sh --print-root)"
  export PLUGIN_TEST_ASSEMBLED_ROOT="$PWD/$assembled_rel"
fi

tmp_base="${RUNNER_TEMP:-/tmp}"
mkdir -p "$tmp_base" || exit 2
work="$(mktemp -d "$tmp_base/check-skills-parallel.XXXXXX")" || exit 2
trap 'rm -rf "$work"' EXIT

declare -a task_names=()
declare -a task_pids=()
declare -A task_hard=()

launch() {
  local name="$1" hard="$2"
  shift 2
  task_names+=("$name")
  task_hard["$name"]="$hard"
  (
    "$@"
  ) >"$work/${name}.log" 2>&1 &
  task_pids+=($!)
}

launch_hygiene() {
  local name="$1" gate="$2" cmd="$3"
  local tmp_script="$work/${gate}.sh"
  printf '%s\n' "$cmd" >"$tmp_script"
  launch "$name" 0 bash scripts/run-hygiene-gate.sh "$gate" "$tmp_script"
}

launch_hygiene "skill_leaf_names" "skill-leaf-names" "scripts/check-skill-leaf-names.sh --check"
launch "eval_quality_test" 1 bash -c 'bash "$(bash scripts/ensure-assembled-plugins.sh --resolve plugins/skill-quality/scripts/check-evals-quality.test.sh)"'
launch_hygiene "skills_hygiene" "skills-hygiene" "bash $hygiene_script"
if [[ "$run_skill_checker" == "true" ]]; then
  launch "skill_verb_contract" 1 bash .github/scripts/pr-require-checks/run-skill-verb-contract.sh
fi
launch "listing_budget_test" 1 bash -c 'bash "$(bash scripts/ensure-assembled-plugins.sh --resolve plugins/skill-quality/scripts/check-listing-budget.test.sh)"'
launch "invocation_probe_test" 1 bash -c 'bash "$(bash scripts/ensure-assembled-plugins.sh --resolve plugins/skill-quality/scripts/measure-invocation.test.sh)"'
launch "validate_invocation_probes" 1 bash .github/scripts/pr-require-checks/validate-invocation-probes.sh
launch_hygiene "portability" "portability-lint" 'bash .github/scripts/pr-require-checks/run-pr-diff-gate.sh --notice "changed skill files against" scripts/check-skill-portability.sh'
launch "aggregate_self_test" 1 scripts/aggregate-hygiene-results.sh --self-test

declare -A outcomes=()
hard_fail=0
for i in "${!task_names[@]}"; do
  name="${task_names[$i]}"
  rc=0
  wait "${task_pids[$i]}" || rc=$?
  printf '::group::%s\n' "$name"
  cat "$work/${name}.log"
  printf '::endgroup::\n'
  if ((rc == 0)); then
    outcomes["$name"]="success"
  else
    outcomes["$name"]="failure"
    if ((task_hard["$name"] == 1)); then
      echo "::error title=${name} failed::check-skills parallel task '${name}' exited ${rc}"
      hard_fail=1
    fi
  fi
done

if [[ -n "$github_output" ]]; then
  {
    printf 'skill_leaf_names=%s\n' "${outcomes[skill_leaf_names]:-failure}"
    printf 'skills_hygiene=%s\n' "${outcomes[skills_hygiene]:-failure}"
    printf 'portability=%s\n' "${outcomes[portability]:-failure}"
  } >>"$github_output"
fi

exit "$hard_fail"
