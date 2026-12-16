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
  plugin-catalog-enablement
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

# shellcheck disable=SC2329 # invoked by hygiene_runner::run
run_one_gate() {
  local gate="$1"
  case "$gate" in
    hook-exec-form) scripts/check-hook-exec-form.sh ;;
    exec-form-windows-probe) scripts/check-exec-form-windows-probe.sh ;;
    cant-fail-scan) gate_cant_fail_scan ;;
    hooks-description) scripts/check-hooks-description.sh ;;
    summary-reader-parity) bash scripts/check-summary-reader-parity.test.sh ;;
    plugin-options-docs) python3 scripts/sync-plugin-options-docs.py --check ;;
    plugin-catalog-enablement) scripts/check-plugin-catalog-enablement.sh ;;
    changelog-parity) scripts/check-changelog-parity.sh --check ;;
    changelog-parity-bump) gate_changelog_parity_bump ;;
    changelog-parity-preserved) gate_changelog_parity_preserved ;;
    changelog-parity-order) scripts/check-changelog-parity.sh --check-order ;;
    changelog-fragments) scripts/check-changelog-fragments.sh --check ;;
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

if [[ -n "${CHECK_PLUGINS_HYGIENE_ONLY:-}" ]]; then
  read -r -a gates <<<"$CHECK_PLUGINS_HYGIENE_ONLY"
else
  gates=("${GATES[@]}")
fi

# shellcheck source=lib/hygiene-runner.sh
. "$SCRIPT_DIR/lib/hygiene-runner.sh"
hygiene_runner::run "$SCRIPT_DIR" "${gates[@]}"
