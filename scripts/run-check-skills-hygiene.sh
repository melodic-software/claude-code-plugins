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
  precompute-compose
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
  local changed=""
  if [[ -n "${DIFF_BASE:-}" ]] && changed=$(git diff --name-only "$DIFF_BASE...HEAD" -- \
    'plugins/*/skills/*/scripts/*' 'plugins/*/skills/*/evals/*' \
    'scripts/check-detector-eval-coverage.sh' .github/workflows/pr-require-checks.yml) && [[ -z "$changed" ]]; then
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
  bash plugins/skill-quality/scripts/check-evals-quality.sh "${sets[@]}"
}

gate_eval_cases() {
  local -a plugins=()
  mg_diff::check_gate '^plugins/evals/|^scripts/run-check-skills-hygiene\.sh$'
  if [[ "${MG_DIFF_ACTIVE:-0}" -eq 1 && "$MG_DIFF_MATCHED" -eq 0 ]]; then
    mapfile -t plugins < <(mg_diff::changed_plugins)
    if [[ "${#plugins[@]}" -eq 0 ]]; then
      echo "::notice::No plugin directory or eval validator changed since $DIFF_BASE; skipping eval-cases on merge_group."
      return 0
    fi
  else
    plugins=(plugins/*/)
  fi
  local status=0 dir suite
  for dir in "${plugins[@]}"; do
    [[ -f "${dir}.claude-plugin/plugin.json" ]] || continue
    suite="$dir$(jq -r '.experimental.evals // "evals"' "${dir}.claude-plugin/plugin.json")"
    [[ -d "$suite" ]] || continue
    python3 plugins/evals/skills/validate/scripts/validate-cases.py "$suite" || status=1
  done
  return "$status"
}

gate_orphaned_fixtures() {
  mg_diff::check_gate '^scripts/(run-check-skills-hygiene\.sh|check-orphaned-fixtures\.sh|orphaned-fixtures-baseline\.txt)$|^plugins/[^/]+/.*(evals/|fixtures/|\.test\.)'
  if [[ "$MG_DIFF_MATCHED" -eq 0 ]]; then
    echo "::notice::No fixture, eval, test, or orphaned-fixture baseline changed since $DIFF_BASE; skipping orphaned-fixtures on merge_group."
    return 0
  fi
  scripts/check-orphaned-fixtures.sh --check
}

gate_precompute_compose() {
  mg_diff::check_gate '^scripts/(run-check-skills-hygiene\.sh|check-skill-precompute-compose\.sh)$'
  if [[ "${MG_DIFF_ACTIVE:-0}" -eq 1 && "$MG_DIFF_MATCHED" -eq 0 ]]; then
    scripts/check-skill-precompute-compose.sh "$DIFF_BASE"
    return $?
  fi
  scripts/check-skill-precompute-compose.sh --all
}

gate_spoke_plugin_root() {
  mg_diff::check_gate '^scripts/(run-check-skills-hygiene\.sh|check-spoke-plugin-root|spoke-plugin-root)|^plugins/[^/]+/skills/'
  if [[ "$MG_DIFF_MATCHED" -eq 0 ]]; then
    echo "::notice::No skill directory or spoke-plugin-root config changed since $DIFF_BASE; skipping spoke-plugin-root on merge_group."
    return 0
  fi
  scripts/check-spoke-plugin-root.sh --check
}

gate_spoke_heading_cites() {
  mg_diff::check_gate '^scripts/(run-check-skills-hygiene\.sh|check-spoke-heading-cites|spoke-heading-cites)|^plugins/[^/]+/skills/'
  if [[ "$MG_DIFF_MATCHED" -eq 0 ]]; then
    echo "::notice::No skill directory or spoke-heading-cites config changed since $DIFF_BASE; skipping spoke-heading-cites on merge_group."
    return 0
  fi
  scripts/check-spoke-heading-cites.sh --check
}

gate_fleet_finding_test_coverage() {
  mg_diff::check_gate '^scripts/(run-check-skills-hygiene\.sh|check-fleet-finding-test-coverage\.sh)$|^plugins/repo-fleet-hygiene/'
  if [[ "$MG_DIFF_MATCHED" -eq 0 ]]; then
    echo "::notice::No repo-fleet-hygiene file or checker changed since $DIFF_BASE; skipping fleet-finding-test-coverage on merge_group."
    return 0
  fi
  scripts/check-fleet-finding-test-coverage.sh --check
}

gate_fleet_audit_doc_grammar() {
  mg_diff::check_gate '^scripts/(run-check-skills-hygiene\.sh|check-fleet-audit-doc-grammar\.sh)$|^plugins/repo-fleet-hygiene/'
  if [[ "$MG_DIFF_MATCHED" -eq 0 ]]; then
    echo "::notice::No repo-fleet-hygiene file or checker changed since $DIFF_BASE; skipping fleet-audit-doc-grammar on merge_group."
    return 0
  fi
  scripts/check-fleet-audit-doc-grammar.sh --check
}

# shellcheck disable=SC2329 # invoked by hygiene_runner::run
run_one_gate() {
  local gate="$1"
  case "$gate" in
    detector-findings-crosswalk) scripts/check-detector-findings-crosswalk.sh --check ;;
    detector-eval-coverage) gate_detector_eval_coverage ;;
    spoke-plugin-root) gate_spoke_plugin_root ;;
    spoke-heading-cites) gate_spoke_heading_cites ;;
    skill-size-ratchets) scripts/check-skill-size-ratchets.sh --check ;;
    orphaned-fixtures) gate_orphaned_fixtures ;;
    fleet-finding-test-coverage) gate_fleet_finding_test_coverage ;;
    fleet-audit-doc-grammar) gate_fleet_audit_doc_grammar ;;
    changed-skills) gate_changed_skills ;;
    evals-quality) gate_evals_quality ;;
    eval-cases) gate_eval_cases ;;
    precompute-compose) gate_precompute_compose ;;
    *)
      echo "error: unknown gate: $gate" >&2
      return 2
      ;;
  esac
}

cd "$REPO_ROOT" || exit 2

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
