#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)" || exit 2

GATES=(
  hook-exec-form
  exec-form-windows-probe
  cant-fail-scan
  hooks-description
  summary-reader-parity
  plugin-options-docs
  changelog-parity
  changelog-parity-bump
  changelog-parity-preserved
  changelog-parity-order
  changelog-fragments
  changelog-fragments-required
  changelog-fragments-release
  vendor-version-bump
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

gate_cant_fail_scan() {
  if [[ -z "${DIFF_BASE:-}" ]]; then
    echo "::notice::No diff base on this ${GITHUB_EVENT_NAME:-unknown} run; check-tests scans the whole tree."
    return 0
  fi
  scripts/check-cant-fail-scan.sh "$DIFF_BASE"
}

require_queued_pr() {
  [[ "${QUEUED_PR:-}" != success ]] || return 0
  echo "::error::The queued pull request could not be resolved; refusing to pass $1."
  return 1
}

run_against_pr_base() {
  local unresolved="$1"
  shift
  if [[ "${GITHUB_EVENT_NAME:-}" == merge_group ]]; then
    # shellcheck disable=SC2310  # the non-zero return IS the handled case
    require_queued_pr "$unresolved" || return 1
    # HEAD^1 checks only this single queued PR's changes in a multi-PR merge group (https://github.com/melodic-software/claude-code-plugins/issues/20032).
    "$@" 'HEAD^1'
  elif [[ -n "${DIFF_BASE:-}" ]]; then
    "$@" "$DIFF_BASE"
  else
    echo "::notice::Declined on a ${GITHUB_EVENT_NAME:-unknown} event; there is no base ref to diff against."
  fi
}

gate_changelog_parity_bump() {
  local -a check=(scripts/check-changelog-parity.sh --check-bump)
  [[ "${GITHUB_EVENT_NAME:-}" == merge_group ]] || check=(env CHANGELOG_PARITY_COLLISIONS=advisory "${check[@]}")
  run_against_pr_base "the bump gate without knowing whether it is the release" "${check[@]}"
}

gate_changelog_parity_preserved() {
  if [[ "${GITHUB_EVENT_NAME:-}" != pull_request ]]; then
    echo "::notice::Declined on a ${GITHUB_EVENT_NAME:-unknown} event; there is no fork point to compare against."
    return 0
  fi
  if [[ -z "${DIFF_BASE:-}" ]]; then
    echo "::notice::Declined on a ${GITHUB_EVENT_NAME:-unknown} event; there is no base ref to diff against."
    return 0
  fi
  scripts/check-changelog-parity.sh --check-preserved "$DIFF_BASE"
}

gate_changelog_fragments_release() {
  if [[ "${GITHUB_EVENT_NAME:-}" == merge_group ]]; then
    # shellcheck disable=SC2310  # the non-zero return IS the handled case
    require_queued_pr "the release gate without knowing whether it is the release" || return 1
    if [[ "${CHANGELOG_HEAD_REF:-}" != release/plugins ]]; then
      echo "::notice::Declined: the queued pull request is not the release."
      return 0
    fi
    if [[ -z "${DIFF_BASE:-}" ]]; then
      echo "::error::The merge group has no usable diff base; refusing to judge the release without the commit it lands on."
      return 1
    fi
    scripts/check-changelog-fragments.sh --check-release "$DIFF_BASE"
  elif [[ "${GITHUB_EVENT_NAME:-}" == pull_request && "${CHANGELOG_HEAD_REF:-}" == release/plugins ]]; then
    if [[ -z "${DIFF_BASE:-}" ]]; then
      echo "::error::The release pull request has no usable diff base; refusing to judge the release without the commit it lands on."
      return 1
    fi
    scripts/check-changelog-fragments.sh --check-release "$DIFF_BASE"
  else
    echo "::notice::Declined: only the release pull request and the merge queue release plugins."
  fi
}

# shellcheck disable=SC2329 # invoked by hygiene_runner::run
run_one_gate() {
  local gate="$1"
  case "$gate" in
    hook-exec-form)
      mg_diff::run_gate "$gate" "plugin hook config, frontmatter, or checker" '^scripts/(run-check-plugins-hygiene\.sh|check-hook-exec-form\.sh|lib/hook-configs\.sh)$|^plugins/[^/]+/(hooks/|\.claude-plugin/plugin\.json$|skills/[^/]+/SKILL\.md$|agents/.*\.md$)' \
        scripts/check-hook-exec-form.sh
      ;;
    exec-form-windows-probe)
      mg_diff::run_gate "$gate" "plugin hook config, frontmatter, or checker" '^scripts/(run-check-plugins-hygiene\.sh|check-exec-form-windows-probe\.sh|lib/hook-configs\.sh)$|^plugins/[^/]+/(hooks/|\.claude-plugin/plugin\.json$|skills/[^/]+/SKILL\.md$|agents/.*\.md$)' \
        scripts/check-exec-form-windows-probe.sh
      ;;
    cant-fail-scan) gate_cant_fail_scan ;;
    hooks-description)
      mg_diff::run_gate "$gate" "hooks.json or checker" '^scripts/(run-check-plugins-hygiene\.sh|check-hooks-description\.sh)$|^plugins/[^/]+/hooks/hooks\.json$' \
        scripts/check-hooks-description.sh
      ;;
    summary-reader-parity)
      mg_diff::run_gate "$gate" "SKILL.md, summary reader, or parity test" '^scripts/(run-check-plugins-hygiene\.sh|check-summary-reader-parity\.test\.sh|cheatsheet-config\.mjs)$|^plugins/skill-quality/scripts/(summary-contract-cases\.json|skill-frontmatter\.sh)$|^\.github/requirements-ci\.txt$|^plugins/[^/]+/skills/[^/]+/SKILL\.md$' \
        bash scripts/check-summary-reader-parity.test.sh
      ;;
    plugin-options-docs)
      mg_diff::run_gate "$gate" "plugin manifest, README, or options-docs sync script" '^scripts/(run-check-plugins-hygiene\.sh|sync-plugin-options-docs\.py)$|^plugins/[^/]+/(\.claude-plugin/plugin\.json|README\.md)$' \
        python3 scripts/sync-plugin-options-docs.py --check
      ;;
    changelog-parity)
      mg_diff::run_gate "$gate" "plugin manifest, CHANGELOG, or changelog-parity script" '^scripts/(run-check-plugins-hygiene\.sh|check-changelog-parity\.sh)$|^\.claude-plugin/marketplace\.json$|^plugins/[^/]+/(\.claude-plugin/plugin\.json|CHANGELOG\.md)$' \
        scripts/check-changelog-parity.sh --check
      ;;
    changelog-parity-bump) gate_changelog_parity_bump ;;
    changelog-parity-preserved) gate_changelog_parity_preserved ;;
    changelog-parity-order)
      mg_diff::run_gate "$gate" "plugin, convention, or contract CHANGELOG or changelog-parity script" '^scripts/(run-check-plugins-hygiene\.sh|check-changelog-parity\.sh)$|^(plugins|docs/conventions|docs/contracts)/[^/]+/CHANGELOG\.md$' \
        scripts/check-changelog-parity.sh --check-order
      ;;
    changelog-fragments)
      mg_diff::run_gate "$gate" "changelog fragment, manifest, or validator" '^scripts/(run-check-plugins-hygiene\.sh|check-changelog-fragments\.sh)$|^\.changes/|^\.claude-plugin/marketplace\.json$|^plugins/[^/]+/\.claude-plugin/plugin\.json$' \
        scripts/check-changelog-fragments.sh --check
      ;;
    changelog-fragments-required)
      run_against_pr_base "the fragment gate without knowing its author and branch" \
        scripts/check-changelog-fragments.sh --check-required
      ;;
    changelog-fragments-release) gate_changelog_fragments_release ;;
    vendor-version-bump)
      run_against_pr_base "the vendor gate without knowing its author" \
        scripts/check-vendor-version-bump.sh --check-bump
      ;;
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

if [[ -n "${CHECK_PLUGINS_HYGIENE_ONLY:-}" ]]; then
  read -r -a gates <<<"$CHECK_PLUGINS_HYGIENE_ONLY"
else
  gates=("${GATES[@]}")
fi

# shellcheck source=lib/hygiene-runner.sh
. "$SCRIPT_DIR/lib/hygiene-runner.sh"
hygiene_runner::run "$SCRIPT_DIR" "${gates[@]}"
