#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)" || exit 2

UNCONDITIONAL_GATES=(
  test-plan-corpus
  selector-live
  lint-ratchets
  ratchet-raises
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

gate_ratchet_raises() {
  if [[ -z "${DIFF_BASE:-}" ]]; then
    echo "::notice::No lane base, so ratchet-raises has nothing to compare with."
    return 0
  fi
  mg_gate ratchet-raises '^scripts/(run-lint-repo-hygiene\.sh|check-ratchet-raises\.py)$|^\.github/(lint-ratchets\.json|approved-ceiling-raises\.txt)$' \
    python3 -I scripts/check-ratchet-raises.py "$DIFF_BASE"
}

gate_lint_ratchets() {
  local rc=0 python_changes="no base"
  local -a base=()
  if [[ -n "${DIFF_BASE:-}" ]]; then
    base=(--base-ref "$DIFF_BASE")
    python_changes="$(git diff --name-only "$DIFF_BASE...HEAD" -- '*.py' '*.pyi' pyrightconfig.json)" || return 2
  fi
  python3 lib/ratchet.py check --file .github/lint-ratchets.json || rc=1
  if [[ -n "$python_changes" ]]; then
    python3 scripts/lint-ratchet.py pyright ${base[@]+"${base[@]}"} || rc=1
  else
    echo "::notice::No Python file changed since $DIFF_BASE, so Pyright has nothing to compare."
  fi
  return "$rc"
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
  # shellcheck disable=SC2310  # the non-zero return IS the handled case
  if mg_diff::unchanged_since_base \
    'plugins/*.md' 'plugins/*/.claude-plugin/plugin.json' 'plugins/*/skills/*' \
    'scripts/check-skill-count-claims.sh' scripts/skill-count-claim-exemptions.txt \
    .github/workflows/pr-require-checks.yml; then
    echo "::notice::No skill-count claim input changed since $DIFF_BASE; the scheduled run scans the whole tree."
    return 0
  fi
  scripts/check-skill-count-claims.sh --check
}

gate_lifecycle_map() {
  # shellcheck disable=SC2310  # the non-zero return IS the handled case
  if mg_diff::unchanged_since_base \
    .claude-plugin/marketplace.json '.github/workflows' \
    docs/conventions/lifecycle-map/README.md scripts/check-lifecycle-map.sh \
    scripts/list-standards-synced-paths.sh \
    .github/workflows/pr-require-checks.yml; then
    echo "::notice::No lifecycle-map input changed since $DIFF_BASE; the scheduled run scans the whole tree."
    return 0
  fi
  scripts/check-lifecycle-map.sh --check
}

mg_gate() {
  local gate="$1"
  shift
  mg_diff::run_gate "$gate" "$gate input" "$@"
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
    convention-yaml-schema)
      mg_diff::run_gate "$gate" "convention YAML, schema, or binding file" '^scripts/(run-lint-repo-hygiene\.sh|check-convention-yaml\.sh)$|^lib/(yaml-subset\.awk|resolve-convention-home\.sh)$|^docs/conventions/|\.schema\.json$|^(AGENTS\.md|\.claude-plugin/marketplace\.json)$' \
        scripts/check-convention-yaml.sh --check
      ;;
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
    docs-only-contract)
      mg_diff::run_gate "$gate" "workflow or docs-only contract file" '^\.github/(workflows|actions)/|^scripts/(run-lint-repo-hygiene\.sh|check-docs-only|docs-only-)' \
        scripts/check-docs-only-gate.sh --check
      ;;
    lane-coverage)
      mg_diff::run_gate "$gate" "workflow or lane-coverage contract file" '^\.github/(workflows|actions)/|^scripts/(run-lint-repo-hygiene\.sh|check-lane-coverage|lane-coverage-)' \
        scripts/check-lane-coverage.sh --check
      ;;
    lychee-online-changed) gate_lychee_online_changed ;;
    next-graph)
      mg_gate "$gate" '^scripts/(run-lint-repo-hygiene\.sh|check-next-graph)|^plugins/session-flow/skills/workflow/(reference/stages\.yaml|context/steps\.md)$|^plugins/.*/skills/.*/SKILL\.md$' \
        python3 scripts/check-next-graph.py
      ;;
    skill-prose-rules)
      mg_gate "$gate" '^scripts/(run-lint-repo-hygiene\.sh|check-skill-prose-rules)|^plugins/.*/skills/.*\.md$' \
        scripts/check-skill-prose-rules.sh --check
      ;;
    eval-raw-transcripts)
      mg_diff::run_gate "$gate" "eval file or raw-transcript scanner" '^scripts/(run-lint-repo-hygiene\.sh|check-eval-raw-transcripts\.)|^plugins/[^/]+/(skills/[^/]+/)?evals/' \
        scripts/check-eval-raw-transcripts.sh --check
      ;;
    eval-upload-scan)
      mg_diff::run_gate "$gate" "eval file or upload scanner" '^scripts/(run-lint-repo-hygiene\.sh|check-eval-upload-scan\.)|^lib/publish-gate\.mjs$|^plugins/[^/]+/(skills/[^/]+/)?evals/' \
        scripts/check-eval-upload-scan.sh --check
      ;;
    skill-count-claims) gate_skill_count_claims ;;
    lifecycle-map) gate_lifecycle_map ;;
    lint-ratchets)
      mg_diff::run_gate "$gate" "Python/JS/TS file or lint-ratchet config" '^scripts/(run-lint-repo-hygiene\.sh|lint-ratchet\.py)$|^lib/ratchet\.py$|^\.github/lint-ratchets\.json$|^(ruff\.toml|pyproject\.toml|biome\.json|pyrightconfig\.json|package\.json|package-lock\.json|\.python-version|\.node-version)$|\.(py|js|mjs|cjs|ts|tsx|jsx)$' \
        gate_lint_ratchets
      ;;
    ratchet-raises) gate_ratchet_raises ;;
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
    contract-clause-coverage)
      mg_diff::run_gate "$gate" "markdown file or contract-clause registry" '^scripts/(run-lint-repo-hygiene\.sh|check-contract-clause-coverage\.py|contract-clause-registry\.json)$|\.md$' \
        python3 scripts/check-contract-clause-coverage.py
      ;;
    test-plan-corpus) gate_test_plan_corpus ;;
    selector-live)
      mg_diff::run_gate "$gate" "selector input, shared-copy manifest, or probed suite" '^scripts/(run-lint-repo-hygiene\.sh|affected-tests|sync-|plan-test-lanes|suite-|lib/)|^lib/(hook-git\.sh|parse-concern-value\.sh)$|^docs/(contracts|conventions)/standards/README\.md$|^\.github/[^/]+\.ya?ml$|^plugins/(github|planning|work-items|python-format|code-metrics|instruction-placement|architecture|source-control|eol-normalizer|disk-hygiene)/|(^|/)([^/]+\.test\.(sh|js|mjs|cjs|ts)|test_[^/]+\.py)$' \
        bash scripts/affected-tests-live.sh
      ;;
    purged-em-dashes)
      mg_diff::run_gate "$gate" "markdown file or em-dash detector config" '^scripts/(run-lint-repo-hygiene\.sh|check-purged-em-dashes\.sh|em-dash-purged-paths\.txt)$|^docs/conventions/ai-slop\.yaml$|^plugins/ai-slop/|\.md$' \
        scripts/check-purged-em-dashes.sh
      ;;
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
