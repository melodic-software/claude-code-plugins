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
  next-graph
  skill-prose-rules
  eval-raw-transcripts
  eval-upload-scan
  lifecycle-map
  context-budget
)

WORKFLOW_GATES=(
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

gate_rules_index() {
  if [[ ! -f AGENTS.md ]]; then
    echo "::notice::No root AGENTS.md; skipping rules-index."
    return 0
  fi
  mg_gate rules-index '^scripts/run-lint-repo-hygiene\.sh$|^AGENTS\.md$|^CLAUDE\.md$|^\.claude/rules/|^plugins/instruction-placement/|(^|/)(AGENTS|CLAUDE)\.md$' \
    bash plugins/instruction-placement/scripts/render-index.sh check --file AGENTS.md
}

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
    scripts/list-standards-synced-paths.sh \
    .github/workflows/pr-require-checks.yml) && [[ -z "$changed" ]]; then
    echo "::notice::No lifecycle-map input changed since $DIFF_BASE; the scheduled run scans the whole tree."
    return 0
  fi
  scripts/check-lifecycle-map.sh --check
}

mg_gate() {
  local gate="$1" pattern="$2"
  shift 2
  mg_diff::check_gate "$pattern"
  if [[ "$MG_DIFF_MATCHED" -eq 0 ]]; then
    echo "::notice::No ${gate} input changed since $DIFF_BASE; skipping ${gate} on merge_group."
    return 0
  fi
  "$@"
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
  mg_diff::check_gate '^scripts/(run-lint-repo-hygiene\.sh|plan-test-lanes|affected-tests|run-plugin-tests|suite-|outside-node-|node-subprojects|test-windows-|python-in-bash-wrappers|run-python-tests-serial|lib/suite-|lib/changed-files|lib/read-list)|^\.github/workflows/pr-test-platforms\.yml$|(^|/)package\.json$|(^|/)([^/]+\.test\.(sh|js|mjs|cjs|ts)|test_[^/]+\.py)$'
  if [[ "$MG_DIFF_MATCHED" -eq 0 ]]; then
    echo "::notice::No test suite, planner, or workflow infra changed since $DIFF_BASE; skipping test-plan-corpus on merge_group."
    return 0
  fi
  local rc=0 plan bash_plan bash_skipped python_plan
  plan="$(bash scripts/plan-test-lanes.sh --skip-covered-python-wrappers 2>/dev/null)" || {
    echo "::error::the whole-tree plan failed"
    return 1
  }
  bash_plan="$(sed -n 's/^bash_plan=//p' <<<"$plan")"
  bash_skipped="$(sed -n 's/^bash_skipped_wrappers=//p' <<<"$plan")"
  python_plan="$(sed -n 's/^python_plan=//p' <<<"$plan")"
  diff <(
    {
      jq -r '.[][]' <<<"$bash_plan"
      jq -r '.[]' <<<"${bash_skipped:-[]}"
    } | LC_ALL=C sort
  ) <(bash scripts/run-plugin-tests.sh --list | LC_ALL=C sort) || {
    echo "::error::the whole-tree bash plan union skipped_wrappers is not the bash runner's corpus, each suite once"
    rc=1
  }
  diff <(jq -r '.[][]' <<<"$python_plan" | LC_ALL=C sort) <(git ls-files --cached --others --exclude-standard |
    awk '{ b = $0; sub(/.*\//, "", b) } b ~ /^test_.*\.py$/ && !/\/evals\/fixtures\//' | LC_ALL=C sort) || {
    echo "::error::the whole-tree Python plan is not every test module but the eval fixtures"
    rc=1
  }
  [[ "$(jq '[.[] | length > 0] | all' <<<"$bash_plan")" == true && "$(jq '[.[] | length > 0] | all' <<<"$python_plan")" == true ]] || {
    echo "::error::a partition of the whole-tree plan is empty"
    rc=1
  }
  local -a node_suites=()
  mapfile -t node_suites < <(git ls-files | grep -E '\.test\.(js|mjs|cjs|ts)$')
  bash scripts/plan-test-lanes.sh -- "${node_suites[@]}" >/dev/null || {
    echo "::error::a Node suite runs through neither a wrapper nor a Node package"
    rc=1
  }
  return "$rc"
}

gate_selector_live() {
  mg_diff::check_gate '^scripts/(run-lint-repo-hygiene\.sh|affected-tests|sync-|plan-test-lanes|suite-|lib/)|^lib/(hook-git\.sh|parse-concern-value\.sh)$|^docs/(contracts|conventions)/standards/README\.md$|^\.github/[^/]+\.ya?ml$|^plugins/(github|planning|work-items|python-format|code-metrics|instruction-placement|architecture|source-control|eol-normalizer|disk-hygiene)/|(^|/)([^/]+\.test\.(sh|js|mjs|cjs|ts)|test_[^/]+\.py)$'
  if [[ "$MG_DIFF_MATCHED" -eq 0 ]]; then
    echo "::notice::No selector input, shared-copy manifest, or probed suite changed since $DIFF_BASE; skipping selector-live on merge_group."
    return 0
  fi
  bash scripts/affected-tests-live.sh
}

gate_lint_ratchets() {
  mg_diff::check_gate '^scripts/(run-lint-repo-hygiene\.sh|lint-ratchet\.py)$|^lib/ratchet\.py$|^\.github/lint-ratchets\.json$|^(ruff\.toml|pyproject\.toml|biome\.json|pyrightconfig\.json|package\.json|package-lock\.json|\.python-version|\.node-version)$|\.(py|js|mjs|cjs|ts|tsx|jsx)$'
  if [[ "$MG_DIFF_MATCHED" -eq 0 ]]; then
    echo "::notice::No Python/JS/TS file or lint-ratchet config changed since $DIFF_BASE; skipping lint-ratchets on merge_group."
    return 0
  fi
  python3 lib/ratchet.py check --file .github/lint-ratchets.json
}

gate_vocabulary() {
  mg_diff::check_gate '^scripts/(run-lint-repo-hygiene\.sh|check-vocabulary\.py|vocabulary-senses\.json)$'
  if [[ "${MG_DIFF_ACTIVE:-0}" -eq 1 && "$MG_DIFF_MATCHED" -eq 0 ]]; then
    local -a changed_files=()
    mapfile -t changed_files < <(mg_diff::existing_changed_files)
    if [[ "${#changed_files[@]}" -eq 0 ]]; then
      echo "::notice::No existing files changed since $DIFF_BASE; skipping vocabulary on merge_group."
      return 0
    fi
    python3 -I scripts/check-vocabulary.py "${changed_files[@]}"
    return $?
  fi
  python3 -I scripts/check-vocabulary.py
}

gate_contract_clause_coverage() {
  mg_diff::check_gate '^scripts/(run-lint-repo-hygiene\.sh|check-contract-clause-coverage\.py|contract-clause-registry\.json)$|\.md$'
  if [[ "$MG_DIFF_MATCHED" -eq 0 ]]; then
    echo "::notice::No markdown file or contract-clause registry changed since $DIFF_BASE; skipping contract-clause-coverage on merge_group."
    return 0
  fi
  python3 scripts/check-contract-clause-coverage.py
}

gate_convention_yaml_schema() {
  mg_diff::check_gate '^scripts/(run-lint-repo-hygiene\.sh|check-convention-yaml\.sh)$|^lib/(yaml-subset\.awk|resolve-convention-home\.sh)$|^docs/conventions/|\.schema\.json$|^(AGENTS\.md|\.claude-plugin/marketplace\.json)$'
  if [[ "$MG_DIFF_MATCHED" -eq 0 ]]; then
    echo "::notice::No convention YAML, schema, or binding file changed since $DIFF_BASE; skipping convention-yaml-schema on merge_group."
    return 0
  fi
  scripts/check-convention-yaml.sh --check
}

gate_purged_em_dashes() {
  mg_diff::check_gate '^scripts/(run-lint-repo-hygiene\.sh|check-purged-em-dashes\.sh|em-dash-purged-paths\.txt)$|^docs/conventions/ai-slop\.yaml$|^plugins/ai-slop/|\.md$'
  if [[ "$MG_DIFF_MATCHED" -eq 0 ]]; then
    echo "::notice::No markdown file or em-dash detector config changed since $DIFF_BASE; skipping purged-em-dashes on merge_group."
    return 0
  fi
  scripts/check-purged-em-dashes.sh
}

gate_eval_upload_scan() {
  mg_diff::check_gate '^scripts/(run-lint-repo-hygiene\.sh|check-eval-upload-scan\.)|^lib/publish-gate\.mjs$|^plugins/[^/]+/(skills/[^/]+/)?evals/'
  if [[ "$MG_DIFF_MATCHED" -eq 0 ]]; then
    echo "::notice::No eval file or upload scanner changed since $DIFF_BASE; skipping eval-upload-scan on merge_group."
    return 0
  fi
  scripts/check-eval-upload-scan.sh --check
}

gate_eval_raw_transcripts() {
  mg_diff::check_gate '^scripts/(run-lint-repo-hygiene\.sh|check-eval-raw-transcripts\.)|^plugins/[^/]+/(skills/[^/]+/)?evals/'
  if [[ "$MG_DIFF_MATCHED" -eq 0 ]]; then
    echo "::notice::No eval file or raw-transcript scanner changed since $DIFF_BASE; skipping eval-raw-transcripts on merge_group."
    return 0
  fi
  scripts/check-eval-raw-transcripts.sh --check
}

gate_docs_only_contract() {
  mg_diff::check_gate '^\.github/(workflows|actions)/|^scripts/(run-lint-repo-hygiene\.sh|check-docs-only|docs-only-)'
  if [[ "$MG_DIFF_MATCHED" -eq 0 ]]; then
    echo "::notice::No workflow or docs-only contract file changed since $DIFF_BASE; skipping docs-only-contract on merge_group."
    return 0
  fi
  scripts/check-docs-only-gate.sh --check
}

gate_lane_coverage() {
  mg_diff::check_gate '^\.github/(workflows|actions)/|^scripts/(run-lint-repo-hygiene\.sh|check-lane-coverage|lane-coverage-)'
  if [[ "$MG_DIFF_MATCHED" -eq 0 ]]; then
    echo "::notice::No workflow or lane-coverage contract file changed since $DIFF_BASE; skipping lane-coverage on merge_group."
    return 0
  fi
  scripts/check-lane-coverage.sh --check
}

run_one_gate() {
  local gate="$1"
  case "$gate" in
    loop-lane-floor-drift)
      mg_gate "$gate" '^scripts/(run-lint-repo-hygiene\.sh|check-loop-lane-floor-drift|sync-hold-floor)|\.md$' \
        scripts/check-loop-lane-floor-drift.sh --check
      ;;
    org-repo-tokens)
      mg_gate "$gate" '^scripts/(run-lint-repo-hygiene\.sh|check-org-repo-tokens)|\.(sh|bash|py|js|mjs|cjs|ts|ya?ml|json|md)$' \
        scripts/check-org-repo-tokens.sh --check
      ;;
    conformance-registry)
      mg_gate "$gate" '^scripts/(run-lint-repo-hygiene\.sh|check-conformance-registry)|^docs/|^scripts/|^\.github/|^plugins/[^/]+/(\.claude-plugin/plugin\.json|README\.md|skills/)' \
        scripts/check-conformance-registry.sh --check
      ;;
    docs-naming)
      mg_gate "$gate" '^scripts/(run-lint-repo-hygiene\.sh|check-docs-naming)|^docs/|\.[mM][dD]$' \
        scripts/check-docs-naming.sh --check
      ;;
    adr-numbers)
      mg_gate "$gate" '^scripts/(run-lint-repo-hygiene\.sh|check-adr-numbers)|^docs/adr/' \
        scripts/check-adr-numbers.sh --check
      ;;
    rules-index) gate_rules_index ;;
    rule-globs) gate_rule_globs ;;
    as-of-recheck)
      mg_gate "$gate" '^scripts/(run-lint-repo-hygiene\.sh|check-as-of-recheck|as-of-recheck-baseline\.txt|shared-copies\.txt)|\.(md|ya?ml|json)$' \
        scripts/check-as-of-recheck.sh --check
      ;;
    reference-verify) gate_reference_verify ;;
    cost-figures)
      mg_gate "$gate" '^scripts/(run-lint-repo-hygiene\.sh|check-cost-figures|cost-figures-(baseline|exempt)\.txt|shared-copies\.txt)|^docs/|^prompts/|^plugins/[^/]+/(README\.md|skills/|agents/|reference/)' \
        scripts/check-cost-figures.sh --check
      ;;
    no-bypass-mode)
      mg_gate "$gate" '^scripts/(run-lint-repo-hygiene\.sh|check-no-bypass-mode|ci-[^/]*\.sh)|^\.github/(workflows|actions|scripts|prompts)/|^\.github/[^/]+\.json$|^prompts/|^plugins/' \
        scripts/check-no-bypass-mode.sh --check
      ;;
    gh-seam-coverage)
      mg_gate "$gate" '^scripts/(run-lint-repo-hygiene\.sh|check-gh-seam-coverage|gh-seam-coverage-baseline\.txt|shared-copies\.txt)|^\.github/(workflows|actions|scripts|capabilities)/|^plugins/' \
        scripts/check-gh-seam-coverage.sh --check
      ;;
    convention-yaml-schema) gate_convention_yaml_schema ;;
    config-cascade-semantics)
      mg_gate "$gate" '^scripts/(run-lint-repo-hygiene\.sh|sync-config-cascade-semantics)|^docs/|^plugins/.*\.(md|sh|py|mjs|ts|yaml|json)$' \
        python3 scripts/sync-config-cascade-semantics.py --check
      ;;
    gather-block)
      mg_gate "$gate" '^scripts/(run-lint-repo-hygiene\.sh|sync-gather-block)|^docs/conventions/gather-block/|^plugins/.*/skills/.*/SKILL\.md$' \
        python3 scripts/sync-gather-block.py --check
      ;;
    code-metrics-config-reference)
      mg_gate "$gate" '^scripts/(run-lint-repo-hygiene\.sh|check-code-metrics-config-reference)|^plugins/code-metrics/|^docs/conventions/code-metrics' \
        python3 scripts/check-code-metrics-config-reference.py
      ;;
    line-citations)
      python3 scripts/check-line-citations.py
      ;;
    stale-base-overlap) gate_stale_base_overlap ;;
    size-check) gate_size_check ;;
    docs-only-contract) gate_docs_only_contract ;;
    lane-coverage) gate_lane_coverage ;;
    lychee-online-changed) gate_lychee_online_changed ;;
    next-graph)
      mg_gate "$gate" '^scripts/(run-lint-repo-hygiene\.sh|check-next-graph)|^plugins/session-flow/skills/workflow/(reference/stages\.yaml|context/steps\.md)$|^plugins/.*/skills/.*/SKILL\.md$' \
        python3 scripts/check-next-graph.py
      ;;
    skill-prose-rules)
      mg_gate "$gate" '^scripts/(run-lint-repo-hygiene\.sh|check-skill-prose-rules)|^plugins/.*/skills/.*\.md$' \
        scripts/check-skill-prose-rules.sh --check
      ;;
    eval-raw-transcripts) gate_eval_raw_transcripts ;;
    eval-upload-scan) gate_eval_upload_scan ;;
    skill-count-claims) gate_skill_count_claims ;;
    lifecycle-map) gate_lifecycle_map ;;
    lint-ratchets) gate_lint_ratchets ;;
    context-budget)
      mg_gate "$gate" '^scripts/run-lint-repo-hygiene\.sh$|^(AGENTS|CLAUDE)\.md$|^prompts/|^plugins/.*/(AGENTS|CLAUDE|SKILL)\.md$|^docs/|^automation\.json$' \
        node "${STANDARDS_DIR:-}/components/context-budget/check-context-budget.mjs" --root .
      ;;
    no-magic-ids)
      mg_gate "$gate" '^scripts/run-lint-repo-hygiene\.sh$|^\.github/|^scripts/|^docs/conventions/|^plugins/' \
        node "${STANDARDS_DIR:-}/components/no-magic-ids/check-no-magic-ids.mjs" --root .
      ;;
    literal-ban-policy)
      mg_gate "$gate" '^scripts/run-lint-repo-hygiene\.sh$|^docs/|^plugins/|^scripts/|^\.github/' \
        node "${STANDARDS_DIR:-}/components/literal-ban-policy/check-literal-bans.mjs" --root .
      ;;
    dead-code-diff) gate_dead_code_diff ;;
    contract-clause-coverage) gate_contract_clause_coverage ;;
    test-plan-corpus) gate_test_plan_corpus ;;
    selector-live) gate_selector_live ;;
    purged-em-dashes) gate_purged_em_dashes ;;
    vocabulary) gate_vocabulary ;;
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

# shellcheck source=lib/merge-group-diff.sh
. "$SCRIPT_DIR/lib/merge-group-diff.sh"
mg_diff::load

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
