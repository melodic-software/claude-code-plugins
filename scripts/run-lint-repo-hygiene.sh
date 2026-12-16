#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)" || exit 2

UNCONDITIONAL_GATES=(
  test-plan-corpus
  selector-live
  lint-ratchets
  vocabulary
  contract-clause-coverage
  convention-yaml-schema
  no-magic-ids
  literal-ban-policy
  dead-code-diff
  purged-em-dashes
  skill-count-claims
  loop-lane-floor-drift
  org-repo-tokens
  conformance-registry
  docs-naming
  adr-numbers
  rules-index
  rule-globs
  as-of-recheck
  reference-verify
  cost-figures
  no-bypass-mode
  gh-seam-coverage
  config-cascade-semantics
  gather-block
  code-metrics-config-reference
  line-citations
  stale-base-overlap
  size-check
  docs-only-contract
  lane-coverage
  lychee-online-changed
  hook-wiring-liveness
  next-graph
  skill-prose-rules
  eval-raw-transcripts
  eval-upload-scan
  lifecycle-map
  bidi-unicode
  context-budget
)

WORKFLOW_GATES=(
  inline-run-budget
  runner-policy
  concurrency-policy
  app-key-references
  artifact-retention
  workflow-template-size
  pr-require-checks-diff-base
)

mode="unconditional"
case "${1:-}" in
  "") ;;
  --workflows) mode="workflows" ;;
  --list-gates)
    printf '%s\n' "${UNCONDITIONAL_GATES[@]}" "${WORKFLOW_GATES[@]}"
    exit 0
    ;;
  -h | --help)
    echo "usage: $(basename "$0") [--workflows | --list-gates]" >&2
    exit 0
    ;;
  *)
    echo "error: unknown argument: $1" >&2
    exit 2
    ;;
esac

gate_rule_globs() {
  if [[ -z "${DIFF_BASE:-}" ]]; then
    echo "::notice::No lane base, so rule-globs has no range to check."
    return 0
  fi
  bash plugins/instruction-placement/scripts/check-rule-globs.sh --base "$DIFF_BASE"
}

gate_reference_verify() {
  if [[ -z "${DIFF_BASE:-}" ]]; then
    echo "::notice::No lane base, so reference-verify has no range to check."
    return 0
  fi
  sh plugins/guardrails/git-hooks/reference-verify.sh --base "$DIFF_BASE"
}

gate_stale_base_overlap() {
  if [[ "${GITHUB_EVENT_NAME:-}" != pull_request ]]; then
    echo "::notice::Declined on a ${GITHUB_EVENT_NAME:-unknown} event; there is no branch tip to compare with the base."
    return 0
  fi
  if [[ -z "${DIFF_BASE:-}" ]]; then
    echo "::notice::Declined on a ${GITHUB_EVENT_NAME:-unknown} event; there is no base ref to compare with the branch tip."
    return 0
  fi
  local ws="${GITHUB_WORKSPACE:-$REPO_ROOT}"
  local head_tree="${RUNNER_TEMP:-/tmp}/stale-base-head"
  git worktree remove --force "$head_tree" 2>/dev/null || rm -rf "$head_tree"
  git worktree add --detach "$head_tree" "${HEAD_SHA:?HEAD_SHA is required}"
  (
    # shellcheck disable=SC2329 # invoked by trap EXIT below
    cleanup() {
      local status=$?
      cd "$ws" || true
      git worktree remove --force "$head_tree" 2>/dev/null || rm -rf "$head_tree" || true
      git worktree prune || true
      exit "$status"
    }
    trap cleanup EXIT
    cd "$head_tree" || exit 1
    "$ws/scripts/check-stale-base-overlap.sh" --warn "$DIFF_BASE"
  )
}

gate_size_check() {
  if [[ -z "${DIFF_BASE:-}" ]]; then
    echo "::notice::Declined on a ${GITHUB_EVENT_NAME:-unknown} event; there is no change to compare with a base."
    return 0
  fi
  bash plugins/code-metrics/skills/audit/scripts/audit-size.sh --check --base "$DIFF_BASE"
}

gate_lychee_online_changed() {
  if [[ "${GITHUB_EVENT_NAME:-}" != pull_request ]]; then
    echo "::notice::Declined on a ${GITHUB_EVENT_NAME:-unknown} event; the pull request run checked its links."
    return 0
  fi
  if [[ -z "${DIFF_BASE:-}" ]]; then
    echo "::notice::Declined on a ${GITHUB_EVENT_NAME:-unknown} event; there is no base ref to diff against."
    return 0
  fi
  scripts/check-changed-links-online.sh "$DIFF_BASE"
}

gate_skill_count_claims() {
  local changed=""
  if [[ -n "${DIFF_BASE:-}" ]] && changed=$(git diff --name-only "$DIFF_BASE...HEAD" -- \
    'plugins/*.md' 'plugins/*/.claude-plugin/plugin.json' 'plugins/*/skills/*' \
    'scripts/check-skill-count-claims.sh' scripts/skill-count-claim-exemptions.txt \
    .github/workflows/pr-require-checks.yml) && [[ -z "$changed" ]]; then
    echo "::notice::No skill-count claim input changed since $DIFF_BASE; the scheduled run scans the whole tree."
    return 0
  fi
  scripts/check-skill-count-claims.sh --check
}

gate_lifecycle_map() {
  local changed=""
  if [[ -n "${DIFF_BASE:-}" ]] && changed=$(git diff --name-only "$DIFF_BASE...HEAD" -- \
    .claude-plugin/marketplace.json '.github/workflows' \
    docs/conventions/lifecycle-map/README.md scripts/check-lifecycle-map.sh \
    .github/workflows/pr-require-checks.yml) && [[ -z "$changed" ]]; then
    echo "::notice::No lifecycle-map input changed since $DIFF_BASE; the scheduled run scans the whole tree."
    return 0
  fi
  scripts/check-lifecycle-map.sh --check
}

gate_bidi_unicode() {
  local -a bidi_files=()
  mapfile -d '' -t bidi_files < <(git ls-files -z -- .github/workflows .github/actions .claude AGENTS.md CLAUDE.md docs)
  node "${STANDARDS_DIR:-}/components/bidi-unicode/check-bidi-unicode.mjs" --root . "${bidi_files[@]}"
}

gate_dead_code_diff() {
  if [[ -z "${DIFF_BASE:-}" ]]; then
    echo "::notice::No lane base, so dead-code-diff has no range to check."
    return 0
  fi
  if [[ "${CI:-}" == "true" ]]; then
    bash scripts/check-dead-code-diff.sh --require-tools --base "$DIFF_BASE"
  else
    bash scripts/check-dead-code-diff.sh --base "$DIFF_BASE"
  fi
}

gate_test_plan_corpus() {
  local rc=0 plan bash_plan python_plan
  plan="$(bash scripts/plan-test-lanes.sh 2>/dev/null)" || {
    echo "::error::the whole-tree plan failed"
    return 1
  }
  bash_plan="$(sed -n 's/^bash_plan=//p' <<<"$plan")"
  python_plan="$(sed -n 's/^python_plan=//p' <<<"$plan")"
  diff <(jq -r '.[][]' <<<"$bash_plan" | LC_ALL=C sort) <(bash scripts/run-plugin-tests.sh --list | LC_ALL=C sort) || {
    echo "::error::the whole-tree bash plan is not the bash runner's corpus, each suite once"
    rc=1
  }
  diff <(jq -r '.[][]' <<<"$python_plan" | LC_ALL=C sort) <(git ls-files --cached --others --exclude-standard |
    awk '{ b = $0; sub(/.*\//, "", b) } b ~ /^test_.*\.py$/ && !/\/evals\/fixtures\//' | LC_ALL=C sort) || {
    echo "::error::the whole-tree Python plan is not every test module but the eval fixtures"
    rc=1
  }
  [[ "$(jq '[.[] | length > 0] | all' <<<"$bash_plan")" == true && "$(jq '[.[] | length > 0] | all' <<<"$python_plan")" == true ]] || {
    echo "::error::a leg of the whole-tree plan is empty"
    rc=1
  }
  local -a node_suites=()
  mapfile -t node_suites < <(git ls-files | grep -E '\.test\.(js|mjs|cjs)$')
  bash scripts/plan-test-lanes.sh -- "${node_suites[@]}" >/dev/null || {
    echo "::error::a Node suite runs through neither a wrapper nor a Node package"
    rc=1
  }
  return "$rc"
}

run_one_gate() {
  local gate="$1"
  case "$gate" in
    loop-lane-floor-drift) scripts/check-loop-lane-floor-drift.sh --check ;;
    org-repo-tokens) scripts/check-org-repo-tokens.sh --check ;;
    conformance-registry) scripts/check-conformance-registry.sh --check ;;
    docs-naming) scripts/check-docs-naming.sh --check ;;
    adr-numbers) scripts/check-adr-numbers.sh --check ;;
    rules-index) bash plugins/instruction-placement/scripts/render-index.sh check --file CLAUDE.md ;;
    rule-globs) gate_rule_globs ;;
    as-of-recheck) scripts/check-as-of-recheck.sh --check ;;
    reference-verify) gate_reference_verify ;;
    cost-figures) scripts/check-cost-figures.sh --check ;;
    no-bypass-mode) scripts/check-no-bypass-mode.sh --check ;;
    gh-seam-coverage) scripts/check-gh-seam-coverage.sh --check ;;
    convention-yaml-schema) scripts/check-convention-yaml.sh --check ;;
    config-cascade-semantics) python3 scripts/sync-config-cascade-semantics.py --check ;;
    gather-block) python3 scripts/sync-gather-block.py --check ;;
    code-metrics-config-reference) python3 scripts/check-code-metrics-config-reference.py ;;
    line-citations) python3 scripts/check-line-citations.py ;;
    stale-base-overlap) gate_stale_base_overlap ;;
    size-check) gate_size_check ;;
    docs-only-contract) scripts/check-docs-only-gate.sh --check ;;
    lane-coverage) scripts/check-lane-coverage.sh --check ;;
    lychee-online-changed) gate_lychee_online_changed ;;
    hook-wiring-liveness) scripts/check-hook-wiring-liveness.sh ;;
    next-graph) python3 scripts/check-next-graph.py ;;
    skill-prose-rules) scripts/check-skill-prose-rules.sh --check ;;
    eval-raw-transcripts) scripts/check-eval-raw-transcripts.sh --check ;;
    eval-upload-scan) scripts/check-eval-upload-scan.sh --check ;;
    skill-count-claims) gate_skill_count_claims ;;
    lifecycle-map) gate_lifecycle_map ;;
    lint-ratchets) python3 lib/ratchet.py check --file .github/lint-ratchets.json ;;
    bidi-unicode) gate_bidi_unicode ;;
    context-budget) node "${STANDARDS_DIR:-}/components/context-budget/check-context-budget.mjs" --root . ;;
    no-magic-ids) node "${STANDARDS_DIR:-}/components/no-magic-ids/check-no-magic-ids.mjs" --root . ;;
    literal-ban-policy) node "${STANDARDS_DIR:-}/components/literal-ban-policy/check-literal-bans.mjs" --root . ;;
    dead-code-diff) gate_dead_code_diff ;;
    contract-clause-coverage) python3 scripts/check-contract-clause-coverage.py ;;
    test-plan-corpus) gate_test_plan_corpus ;;
    selector-live) bash scripts/affected-tests-live.sh ;;
    purged-em-dashes) scripts/check-purged-em-dashes.sh ;;
    vocabulary) python3 -I scripts/check-vocabulary.py ;;
    inline-run-budget) node "${STANDARDS_DIR:-}/components/inline-run-budget/check-inline-run-budget.mjs" --root . ;;
    runner-policy) node "${STANDARDS_DIR:-}/components/runner-policy/runner-policy.mjs" --root . ;;
    concurrency-policy) node "${STANDARDS_DIR:-}/components/concurrency-policy/concurrency-policy.mjs" --root . ;;
    app-key-references) scripts/check-app-key-references.sh --check ;;
    artifact-retention) scripts/check-artifact-retention.sh --check ;;
    workflow-template-size) scripts/check-workflow-template-size.sh --check ;;
    pr-require-checks-diff-base) scripts/check-pr-require-checks-diff-base.sh --check ;;
    *)
      echo "error: unknown gate: $gate" >&2
      return 2
      ;;
  esac
}

cd "$REPO_ROOT" || exit 2

if [[ -n "${LINT_REPO_HYGIENE_ONLY:-}" ]]; then
  read -r -a gates <<<"$LINT_REPO_HYGIENE_ONLY"
elif [[ "$mode" == "workflows" ]]; then
  gates=("${WORKFLOW_GATES[@]}")
else
  gates=("${UNCONDITIONAL_GATES[@]}")
fi

# shellcheck source=lib/hygiene-runner.sh
. "$SCRIPT_DIR/lib/hygiene-runner.sh"
hygiene_runner::run "$SCRIPT_DIR" "${gates[@]}"
