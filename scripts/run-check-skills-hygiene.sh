#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)" || exit 2

GATES=(
  detector-findings-crosswalk
  detector-eval-coverage
  spoke-plugin-root
  spoke-heading-cites
  skill-size-ratchets
  orphaned-fixtures
  fleet-finding-test-coverage
  fleet-audit-doc-grammar
  changed-skills
  evals-quality
  eval-cases
  eval-grader-separation
)

case "${1:-}" in
  "") ;;
  --list-gates)
    printf '%s\n' "${GATES[@]}"
    exit 0
    ;;
  -h | --help)
    echo "usage: $(basename "$0") [--list-gates]" >&2
    exit 0
    ;;
  *)
    echo "error: unknown argument: $1" >&2
    exit 2
    ;;
esac

gate_detector_eval_coverage() {
  # shellcheck disable=SC2310  # false-positive: the non-zero return IS the handled case
  if mg_diff::unchanged_since_base \
    'plugins/*/skills/*/scripts/*' 'plugins/*/skills/*/evals/*' \
    'scripts/check-detector-eval-coverage.sh' .github/workflows/pr-require-checks.yml; then
    echo "::notice::No skill script or eval set changed since $DIFF_BASE; the scheduled run checks every pair."
    return 0
  fi
  scripts/check-detector-eval-coverage.sh --check
}

gate_changed_skills() {
  if [[ -z "${DIFF_BASE:-}" ]]; then
    echo "::notice::Declined on a ${GITHUB_EVENT_NAME:-unknown} event; there is no base ref to diff changed skills against."
    return 0
  fi
  scripts/check-changed-skills.sh "$DIFF_BASE"
}

gate_eval_grader_separation() {
  if [[ -z "${DIFF_BASE:-}" ]]; then
    echo "::notice::Declined on a ${GITHUB_EVENT_NAME:-unknown} event; there is no base ref to diff skill and eval changes against."
    return 0
  fi
  scripts/check-eval-grader-separation.sh "$DIFF_BASE"
}

gate_evals_quality() {
  local -a sets=(plugins/*/skills/*/evals/evals.json)
  local changed=""
  if [[ -n "${DIFF_BASE:-}" ]] && changed=$(git diff --name-only "$DIFF_BASE...HEAD" -- \
    'plugins/*/skills/*' 'plugins/skill-quality/scripts/check-evals-quality*' \
    .github/workflows/pr-require-checks.yml); then
    if [[ -z "$changed" ]]; then
      sets=()
    elif ! grep -qvE '^plugins/[^/]+/skills/[^/]+/' <<<"$changed"; then
      mapfile -t sets < <(sed -nE 's#^(plugins/[^/]+/skills/[^/]+)/.*#\1/evals/evals.json#p' <<<"$changed" |
        sort -u | while read -r f; do [[ -f "$f" ]] && echo "$f"; done)
    fi
    if [[ "${#sets[@]}" -eq 0 ]]; then
      echo "::notice::No skill directory with an eval set changed since $DIFF_BASE; the scheduled run lints every set."
      return 0
    fi
  fi
  local check_script="plugins/skill-quality/scripts/check-evals-quality.sh"
  if [[ -f scripts/ensure-assembled-plugins.sh ]] &&
    bash scripts/ensure-assembled-plugins.sh --should-use 2>/dev/null; then
    check_script="$(bash scripts/ensure-assembled-plugins.sh --resolve "$check_script")"
  fi
  bash "$check_script" "${sets[@]}"
}

gate_eval_cases() {
  local -a plugins=()
  mg_diff::check_gate eval-cases '^plugins/evals/|^scripts/run-check-skills-hygiene\.sh$'
  if [[ "${MG_DIFF_ACTIVE:-0}" -eq 1 && "$MG_DIFF_MATCHED" -eq 0 ]]; then
    mapfile -t plugins < <(mg_diff::changed_plugins)
    if [[ "${#plugins[@]}" -eq 0 ]]; then
      echo "::notice::No plugin directory or eval validator changed since $DIFF_BASE; skipping eval-cases on $MG_DIFF_EVENT."
      return 0
    fi
  else
    plugins=(plugins/*/)
  fi
  local status=0 dir suite assembled_root="" validate_script="plugins/evals/skills/validate/scripts/validate-cases.py"
  if [[ -f scripts/ensure-assembled-plugins.sh ]] &&
    bash scripts/ensure-assembled-plugins.sh --should-use 2>/dev/null; then
    bash scripts/ensure-assembled-plugins.sh --all >/dev/null || return 2
    assembled_root="$(bash scripts/ensure-assembled-plugins.sh --print-root)"
    validate_script="$assembled_root/$validate_script"
  fi
  for dir in "${plugins[@]}"; do
    [[ -f "${dir}.claude-plugin/plugin.json" ]] || continue
    suite="$dir$(jq -r '.experimental.evals // "evals"' "${dir}.claude-plugin/plugin.json")"
    [[ -d "$suite" ]] || continue
    if [[ -n "$assembled_root" && -d "$assembled_root/$suite" ]]; then
      python3 "$validate_script" "$assembled_root/$suite" || status=1
    else
      python3 "$validate_script" "$suite" || status=1
    fi
  done
  return "$status"
}

run_one_gate() {
  local gate="$1"
  case "$gate" in
    detector-findings-crosswalk) scripts/check-detector-findings-crosswalk.sh --check ;;
    detector-eval-coverage) gate_detector_eval_coverage ;;
    spoke-plugin-root)
      mg_diff::run_gate "$gate" "skill directory or spoke-plugin-root config" '^scripts/(run-check-skills-hygiene\.sh|check-spoke-plugin-root|spoke-plugin-root)|^plugins/[^/]+/skills/' \
        scripts/check-spoke-plugin-root.sh --check
      ;;
    spoke-heading-cites)
      mg_diff::run_gate "$gate" "skill directory or spoke-heading-cites config" '^scripts/(run-check-skills-hygiene\.sh|check-spoke-heading-cites|spoke-heading-cites)|^plugins/[^/]+/skills/' \
        scripts/check-spoke-heading-cites.sh --check
      ;;
    skill-size-ratchets) scripts/check-skill-size-ratchets.sh --check ;;
    orphaned-fixtures)
      mg_diff::run_gate "$gate" "fixture, eval, test, or orphaned-fixture baseline" '^scripts/(run-check-skills-hygiene\.sh|check-orphaned-fixtures\.sh|orphaned-fixtures-baseline\.txt)$|^plugins/[^/]+/.*(evals/|fixtures/|\.test\.)' \
        scripts/check-orphaned-fixtures.sh --check
      ;;
    fleet-finding-test-coverage)
      mg_diff::run_gate "$gate" "repo-fleet-hygiene file or checker" '^scripts/(run-check-skills-hygiene\.sh|check-fleet-finding-test-coverage\.sh)$|^plugins/repo-fleet-hygiene/' \
        scripts/check-fleet-finding-test-coverage.sh --check
      ;;
    fleet-audit-doc-grammar)
      mg_diff::run_gate "$gate" "repo-fleet-hygiene file or checker" '^scripts/(run-check-skills-hygiene\.sh|check-fleet-audit-doc-grammar\.sh)$|^plugins/repo-fleet-hygiene/' \
        scripts/check-fleet-audit-doc-grammar.sh --check
      ;;
    changed-skills) gate_changed_skills ;;
    evals-quality) gate_evals_quality ;;
    eval-cases) gate_eval_cases ;;
    eval-grader-separation) gate_eval_grader_separation ;;
    *)
      echo "error: unknown gate: $gate" >&2
      return 2
      ;;
  esac
}

cd "$REPO_ROOT" || exit 2

if [[ -f scripts/ensure-assembled-plugins.sh ]] &&
  bash scripts/ensure-assembled-plugins.sh --should-use 2>/dev/null; then
  bash scripts/ensure-assembled-plugins.sh --all >/dev/null || exit 2
  _assembled_rel="$(bash scripts/ensure-assembled-plugins.sh --print-root)"
  export PLUGIN_TEST_ASSEMBLED_ROOT="$REPO_ROOT/$_assembled_rel"
fi

# shellcheck source=lib/merge-group-diff.sh
. "$SCRIPT_DIR/lib/merge-group-diff.sh"
mg_diff::load

if [[ -n "${CHECK_SKILLS_HYGIENE_ONLY:-}" ]]; then
  read -r -a gates <<<"$CHECK_SKILLS_HYGIENE_ONLY"
else
  gates=("${GATES[@]}")
fi

# shellcheck source=lib/hygiene-runner.sh
. "$SCRIPT_DIR/lib/hygiene-runner.sh"
hygiene_runner::run "$SCRIPT_DIR" "${gates[@]}"
