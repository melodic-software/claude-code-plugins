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

gate_changelog_parity_bump() {
  if [[ "${GITHUB_EVENT_NAME:-}" == merge_group ]]; then
    if [[ "${QUEUED_PR:-}" != success ]]; then
      echo "::error::The queued pull request could not be resolved; refusing to pass the bump gate without knowing whether it is the release."
      return 1
    fi
    # HEAD^1 checks only this single queued PR's changes in a multi-PR merge group (https://github.com/melodic-software/claude-code-plugins/issues/20032).
    scripts/check-changelog-parity.sh --check-bump 'HEAD^1'
  elif [[ -n "${DIFF_BASE:-}" ]]; then
    CHANGELOG_PARITY_COLLISIONS=advisory scripts/check-changelog-parity.sh --check-bump "$DIFF_BASE"
  else
    echo "::notice::Declined on a ${GITHUB_EVENT_NAME:-unknown} event; there is no base ref to diff against."
  fi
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

gate_changelog_fragments_required() {
  if [[ "${GITHUB_EVENT_NAME:-}" == merge_group ]]; then
    if [[ "${QUEUED_PR:-}" != success ]]; then
      echo "::error::The queued pull request could not be resolved; refusing to pass the fragment gate without knowing its author and branch."
      return 1
    fi
    # HEAD^1 checks only this single queued PR's changed plugins in a multi-PR merge group (https://github.com/melodic-software/claude-code-plugins/issues/20032).
    scripts/check-changelog-fragments.sh --check-required 'HEAD^1'
  elif [[ -n "${DIFF_BASE:-}" ]]; then
    scripts/check-changelog-fragments.sh --check-required "$DIFF_BASE"
  else
    echo "::notice::Declined on a ${GITHUB_EVENT_NAME:-unknown} event; there is no base ref to diff against."
  fi
}

gate_changelog_fragments_release() {
  if [[ "${GITHUB_EVENT_NAME:-}" == merge_group ]]; then
    if [[ "${QUEUED_PR:-}" != success ]]; then
      echo "::error::The queued pull request could not be resolved; refusing to pass the release gate without knowing whether it is the release."
      return 1
    fi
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

gate_vendor_version_bump() {
  if [[ "${GITHUB_EVENT_NAME:-}" == merge_group ]]; then
    if [[ "${QUEUED_PR:-}" != success ]]; then
      echo "::error::The queued pull request could not be resolved; refusing to pass the vendor gate without knowing its author."
      return 1
    fi
    # HEAD^1 checks only this single queued PR's vendor edits in a multi-PR merge group (https://github.com/melodic-software/claude-code-plugins/issues/20032).
    scripts/check-vendor-version-bump.sh --check-bump 'HEAD^1'
  elif [[ -n "${DIFF_BASE:-}" ]]; then
    scripts/check-vendor-version-bump.sh --check-bump "$DIFF_BASE"
  else
    echo "::notice::Declined on a ${GITHUB_EVENT_NAME:-unknown} event; there is no base ref to diff against."
  fi
}

gate_hook_exec_form() {
  mg_diff::check_gate '^scripts/(run-check-plugins-hygiene\.sh|check-hook-exec-form\.sh|lib/hook-configs\.sh)$|^plugins/[^/]+/(hooks/|\.claude-plugin/plugin\.json$|skills/[^/]+/SKILL\.md$|agents/.*\.md$)'
  if [[ "$MG_DIFF_MATCHED" -eq 0 ]]; then
    echo "::notice::No plugin hook config, frontmatter, or checker changed since $DIFF_BASE; skipping hook-exec-form on merge_group."
    return 0
  fi
  scripts/check-hook-exec-form.sh
}

gate_exec_form_windows_probe() {
  mg_diff::check_gate '^scripts/(run-check-plugins-hygiene\.sh|check-exec-form-windows-probe\.sh|lib/hook-configs\.sh)$|^plugins/[^/]+/(hooks/|\.claude-plugin/plugin\.json$|skills/[^/]+/SKILL\.md$|agents/.*\.md$)'
  if [[ "$MG_DIFF_MATCHED" -eq 0 ]]; then
    echo "::notice::No plugin hook config, frontmatter, or checker changed since $DIFF_BASE; skipping exec-form-windows-probe on merge_group."
    return 0
  fi
  scripts/check-exec-form-windows-probe.sh
}

gate_hooks_description() {
  mg_diff::check_gate '^scripts/(run-check-plugins-hygiene\.sh|check-hooks-description\.sh)$|^plugins/[^/]+/hooks/hooks\.json$'
  if [[ "$MG_DIFF_MATCHED" -eq 0 ]]; then
    echo "::notice::No hooks.json or checker changed since $DIFF_BASE; skipping hooks-description on merge_group."
    return 0
  fi
  scripts/check-hooks-description.sh
}

gate_summary_reader_parity() {
  mg_diff::check_gate '^scripts/(run-check-plugins-hygiene\.sh|check-summary-reader-parity\.test\.sh|cheatsheet-config\.mjs)$|^plugins/skill-quality/scripts/(summary-contract-cases\.json|skill-frontmatter\.sh)$|^\.github/requirements-ci\.txt$|^plugins/[^/]+/skills/[^/]+/SKILL\.md$'
  if [[ "$MG_DIFF_MATCHED" -eq 0 ]]; then
    echo "::notice::No SKILL.md, summary reader, or parity test changed since $DIFF_BASE; skipping summary-reader-parity on merge_group."
    return 0
  fi
  bash scripts/check-summary-reader-parity.test.sh
}

gate_plugin_options_docs() {
  mg_diff::check_gate '^scripts/(run-check-plugins-hygiene\.sh|sync-plugin-options-docs\.py)$|^plugins/[^/]+/(\.claude-plugin/plugin\.json|README\.md)$'
  if [[ "$MG_DIFF_MATCHED" -eq 0 ]]; then
    echo "::notice::No plugin manifest, README, or options-docs sync script changed since $DIFF_BASE; skipping plugin-options-docs on merge_group."
    return 0
  fi
  python3 scripts/sync-plugin-options-docs.py --check
}

gate_changelog_parity() {
  mg_diff::check_gate '^scripts/(run-check-plugins-hygiene\.sh|check-changelog-parity\.sh)$|^\.claude-plugin/marketplace\.json$|^plugins/[^/]+/(\.claude-plugin/plugin\.json|CHANGELOG\.md)$'
  if [[ "$MG_DIFF_MATCHED" -eq 0 ]]; then
    echo "::notice::No plugin manifest, CHANGELOG, or changelog-parity script changed since $DIFF_BASE; skipping changelog-parity on merge_group."
    return 0
  fi
  scripts/check-changelog-parity.sh --check
}

gate_changelog_parity_order() {
  mg_diff::check_gate '^scripts/(run-check-plugins-hygiene\.sh|check-changelog-parity\.sh)$|^(plugins|docs/conventions|docs/contracts)/[^/]+/CHANGELOG\.md$'
  if [[ "$MG_DIFF_MATCHED" -eq 0 ]]; then
    echo "::notice::No plugin, convention, or contract CHANGELOG or changelog-parity script changed since $DIFF_BASE; skipping changelog-parity-order on merge_group."
    return 0
  fi
  scripts/check-changelog-parity.sh --check-order
}

gate_changelog_fragments() {
  mg_diff::check_gate '^scripts/(run-check-plugins-hygiene\.sh|check-changelog-fragments\.sh)$|^\.changes/|^\.claude-plugin/marketplace\.json$|^plugins/[^/]+/\.claude-plugin/plugin\.json$'
  if [[ "$MG_DIFF_MATCHED" -eq 0 ]]; then
    echo "::notice::No changelog fragment, manifest, or validator changed since $DIFF_BASE; skipping changelog-fragments on merge_group."
    return 0
  fi
  scripts/check-changelog-fragments.sh --check
}

# shellcheck disable=SC2329 # invoked by hygiene_runner::run
run_one_gate() {
  local gate="$1"
  case "$gate" in
    hook-exec-form) gate_hook_exec_form ;;
    exec-form-windows-probe) gate_exec_form_windows_probe ;;
    cant-fail-scan) gate_cant_fail_scan ;;
    hooks-description) gate_hooks_description ;;
    summary-reader-parity) gate_summary_reader_parity ;;
    plugin-options-docs) gate_plugin_options_docs ;;
    changelog-parity) gate_changelog_parity ;;
    changelog-parity-bump) gate_changelog_parity_bump ;;
    changelog-parity-preserved) gate_changelog_parity_preserved ;;
    changelog-parity-order) gate_changelog_parity_order ;;
    changelog-fragments) gate_changelog_fragments ;;
    changelog-fragments-required) gate_changelog_fragments_required ;;
    changelog-fragments-release) gate_changelog_fragments_release ;;
    vendor-version-bump) gate_vendor_version_bump ;;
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
