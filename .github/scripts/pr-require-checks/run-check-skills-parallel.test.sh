#!/usr/bin/env bash
# test-scope: .github/scripts/pr-require-checks/run-check-skills-parallel.sh
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$SELF_DIR/../../.." && pwd)"
SCRIPT="$SELF_DIR/run-check-skills-parallel.sh"

# shellcheck source=scripts/lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"

TMP="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP"' EXIT

repo="$TMP/repo"
mkdir -p "$repo/scripts" "$repo/.github/scripts/pr-require-checks" "$repo/plugins/skill-quality/scripts"
cp "$ROOT/scripts/run-hygiene-gate.sh" "$repo/scripts/"

make_stub() {
  local path="$1" body="$2"
  printf '#!/usr/bin/env bash\n%s\n' "$body" >"$repo/$path"
  chmod +x "$repo/$path"
}

make_stub "scripts/ensure-assembled-plugins.sh" '
case "${1:-}" in
  --should-use) exit 1 ;;
  --resolve) printf "%s\n" "$2" ;;
esac'
make_stub "scripts/check-skill-leaf-names.sh" 'echo leaf-ok; exit "${LEAF_RC:-0}"'
make_stub "scripts/run-check-skills-hygiene.sh" 'echo hygiene-ok; exit "${HYGIENE_RC:-0}"'
make_stub "scripts/aggregate-hygiene-results.sh" 'echo agg-ok; exit "${AGG_RC:-0}"'
make_stub "plugins/skill-quality/scripts/check-evals-quality.test.sh" 'echo evals-ok'
make_stub "plugins/skill-quality/scripts/check-listing-budget.test.sh" 'echo budget-ok'
make_stub "plugins/skill-quality/scripts/measure-invocation.test.sh" 'echo probe-test-ok'
make_stub ".github/scripts/pr-require-checks/run-skill-verb-contract.sh" 'echo verb-ok; exit "${VERB_RC:-0}"'
make_stub ".github/scripts/pr-require-checks/validate-invocation-probes.sh" 'echo probes-ok'
make_stub ".github/scripts/pr-require-checks/run-pr-diff-gate.sh" 'echo port-ok; exit "${PORT_RC:-0}"'

: >"$TMP/out"
(cd "$repo" && RUNNER_TEMP="$TMP/r1" GITHUB_OUTPUT="$TMP/out" bash "$SCRIPT" >/dev/null)
rc=$?
if [[ "$rc" -eq 0 ]] &&
  grep -qxF 'skill_leaf_names=success' "$TMP/out" &&
  grep -qxF 'skills_hygiene=success' "$TMP/out" &&
  grep -qxF 'portability=success' "$TMP/out"; then
  ok "all parallel skill checks pass and emit hygiene outcomes"
else
  bad "all parallel skill checks pass" "rc=$rc out=$(cat "$TMP/out")"
fi

: >"$TMP/out"
(cd "$repo" && HYGIENE_RC=1 RUNNER_TEMP="$TMP/r2" GITHUB_OUTPUT="$TMP/out" bash "$SCRIPT" >/dev/null)
rc=$?
if [[ "$rc" -eq 0 ]] &&
  grep -qxF 'skills_hygiene=failure' "$TMP/out" &&
  grep -qxF 'skill_leaf_names=success' "$TMP/out"; then
  ok "hygiene gate failure records failure outcome without blocking aggregator"
else
  bad "hygiene gate failure recording" "rc=$rc out=$(cat "$TMP/out")"
fi

: >"$TMP/out"
(cd "$repo" && VERB_RC=1 RUNNER_TEMP="$TMP/r3" GITHUB_OUTPUT="$TMP/out" bash "$SCRIPT" >/dev/null 2>&1)
rc=$?
if [[ "$rc" -eq 1 ]]; then
  ok "hard check failure exits non-zero"
else
  bad "hard check failure exits non-zero" "rc=$rc"
fi

test_harness::report
