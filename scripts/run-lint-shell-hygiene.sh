#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)" || exit 2

GATES=(
  killswitch-hoist
  hook-slow-shapes
  silent-skips
  discriminating-test-skips
  fixture-git-isolation
  pipefail-grep-q
  test-tmp-cleanup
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

gate_fixture_git_isolation() {
  local changed=""
  if [[ -n "${DIFF_BASE:-}" ]] && changed=$(git diff --name-only "$DIFF_BASE...HEAD" -- \
    '*.sh' '*.py' '*.test.mjs' '*.test.js' '*.test.cjs' '*.test.ts' scripts/lib/fixture-git-isolation-scan.awk \
    scripts/fixture-git-isolation-baseline.txt \
    scripts/fixture-git-global-baseline.txt .github/workflows/pr-require-checks.yml) &&
    [[ -z "$changed" ]]; then
    echo "::notice::No shell, Python or JS test file changed since $DIFF_BASE; the scheduled run scans the whole tree."
    return 0
  fi
  scripts/check-fixture-git-isolation.sh --check
}

# shellcheck disable=SC2329 # invoked by hygiene_runner::run
run_one_gate() {
  local gate="$1"
  case "$gate" in
    killswitch-hoist) scripts/check-killswitch-hoist.sh ;;
    hook-slow-shapes) scripts/check-hook-slow-shapes.sh ;;
    silent-skips) scripts/check-silent-skips.sh ;;
    discriminating-test-skips) scripts/check-discriminating-test-skips.sh ;;
    fixture-git-isolation) gate_fixture_git_isolation ;;
    pipefail-grep-q) scripts/check-pipefail-grep-q.sh ;;
    test-tmp-cleanup) scripts/check-test-tmp-cleanup.sh --check ;;
    *)
      echo "error: unknown gate: $gate" >&2
      return 2
      ;;
  esac
}

cd "$REPO_ROOT" || exit 2

if [[ -n "${LINT_SHELL_HYGIENE_ONLY:-}" ]]; then
  read -r -a gates <<<"$LINT_SHELL_HYGIENE_ONLY"
else
  gates=("${GATES[@]}")
fi

# shellcheck source=lib/hygiene-runner.sh
. "$SCRIPT_DIR/lib/hygiene-runner.sh"
hygiene_runner::run "$SCRIPT_DIR" "${gates[@]}"
