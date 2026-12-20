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
  local -a plugins=(plugins/*/)
  local status=0 dir suite
  for dir in "${plugins[@]}"; do
    [[ -f "${dir}.claude-plugin/plugin.json" ]] || continue
    suite="$dir$(jq -r '.experimental.evals // "evals"' "${dir}.claude-plugin/plugin.json")"
    [[ -d "$suite" ]] || continue
    python3 plugins/evals/skills/validate/scripts/validate-cases.py "$suite" || status=1
  done
  return "$status"
}

# shellcheck disable=SC2329 # invoked by hygiene_runner::run
run_one_gate() {
  local gate="$1"
  case "$gate" in
    detector-findings-crosswalk) scripts/check-detector-findings-crosswalk.sh --check ;;
    detector-eval-coverage) gate_detector_eval_coverage ;;
    spoke-plugin-root) scripts/check-spoke-plugin-root.sh --check ;;
    spoke-heading-cites) scripts/check-spoke-heading-cites.sh --check ;;
    skill-size-ratchets) scripts/check-skill-size-ratchets.sh --check ;;
    orphaned-fixtures) scripts/check-orphaned-fixtures.sh --check ;;
    fleet-finding-test-coverage) scripts/check-fleet-finding-test-coverage.sh --check ;;
    fleet-audit-doc-grammar) scripts/check-fleet-audit-doc-grammar.sh --check ;;
    changed-skills) gate_changed_skills ;;
    evals-quality) gate_evals_quality ;;
    eval-cases) gate_eval_cases ;;
    precompute-compose) scripts/check-skill-precompute-compose.sh --all ;;
    *)
      echo "error: unknown gate: $gate" >&2
      return 2
      ;;
  esac
}

cd "$REPO_ROOT" || exit 2

if [[ -n "${CHECK_SKILLS_HYGIENE_ONLY:-}" ]]; then
  read -r -a gates <<<"$CHECK_SKILLS_HYGIENE_ONLY"
else
  gates=("${GATES[@]}")
fi

# shellcheck source=lib/hygiene-runner.sh
. "$SCRIPT_DIR/lib/hygiene-runner.sh"
hygiene_runner::run "$SCRIPT_DIR" "${gates[@]}"
