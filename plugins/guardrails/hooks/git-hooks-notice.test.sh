#!/usr/bin/env bash
# test-scope: plugins/guardrails/git-hooks/content-scan.sh plugins/guardrails/git-hooks/gitleaks-scan.sh plugins/guardrails/git-hooks/gitleaks-content.toml plugins/guardrails/git-hooks/pre-push-content.sh plugins/guardrails/hooks/yaml-subset.awk lib/automation-conventions-query.jq lib/automation-conventions-query.mjs lib/automation-conventions.sh lib/git-hooks/missing-tool.sh lib/git-hooks/standards-check-lib.sh lib/standards-checkout.sh plugins/guardrails/git-hooks/commit-ranges.awk plugins/guardrails/git-hooks/non-reindent-ranges.awk plugins/guardrails/git-hooks/push-destination.sh
# test-scope: plugins/guardrails/.claude-plugin/plugin.json plugins/guardrails/prerequisites.json plugins/guardrails/lib/prerequisites.mjs plugins/guardrails/hooks/hooks.json
# test-scope: plugins/guardrails/git-hooks/commit-msg-convention.sh plugins/guardrails/git-hooks/pre-commit-content.sh plugins/guardrails/git-hooks/reference-verify.sh
# test-scope: plugins/guardrails/hooks/abort-boundary.sh plugins/guardrails/hooks/cli-flag-verify.sh plugins/guardrails/hooks/hook-git.sh plugins/guardrails/hooks/hook-json.sh plugins/guardrails/hooks/hook-output.sh plugins/guardrails/hooks/hook-path.sh plugins/guardrails/hooks/hook-stdin.sh plugins/guardrails/hooks/resolve-convention-pattern.sh
# test-scope: plugins/guardrails/hooks/run-guards.sh plugins/guardrails/hooks/skill-reference-verify.sh plugins/guardrails/hooks/stale-path-verify.sh plugins/guardrails/lib/git-hooks/check-lib.sh
# test-scope: plugins/guardrails/lib/path-detection/hardcoded-path-patterns.sh plugins/guardrails/lib/path-detection/machine-path-patterns.sh
# test-scope: plugins/guardrails/lib/secret-detection/secret-patterns.sh plugins/guardrails/lib/verification/cli-flag-cache.sh plugins/guardrails/lib/verification/verify-cli-flag.sh
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

HERE="$(cd "${BASH_SOURCE[0]%/*}" && pwd)"
ROOT="$(cd "$HERE/.." && pwd)"
WORK="$(mktemp -d)" || exit 2
trap 'rm -rf "$WORK"' EXIT

# shellcheck source=../lib/git-hooks-test-helpers.sh
source "$ROOT/lib/git-hooks-test-helpers.sh"

expect "prerequisites.json opts into the session probe behind GIT_HOOKS_NOTICE_ENABLED" GIT_HOOKS_NOTICE_ENABLED \
  "$(jq -r '.session_probe.run_if_unset_or_true' "$ROOT/prerequisites.json" | tr -d '\r')"
args=("$ROOT/lib/prerequisites.mjs" probe "$ROOT")

REPO="$WORK/repo"
git init -q -b main "$REPO"
run_row() {
  ((${#args[@]})) || return 0
  printf '{"session_id":"%s"}' "$1" |
    env CLAUDE_PROJECT_DIR="$REPO" CLAUDE_PLUGIN_DATA="$WORK/data" node "${args[@]}" 2>/dev/null
}

out="$(run_row s1)"
expect "a clone without the entries is told how to install them" yes \
  "$(grep -qF '/guardrails:setup apply install-git-hooks' <<<"$out" && echo yes)"

for e in $(jq -r '.entries[].name' "$ROOT/git-hooks/entries.json"); do
  node "$ROOT/lib/git-hooks/install.mjs" decline --entry "$e" --repo "$REPO" --plugin-root "$ROOT" >/dev/null 2>&1
done
expect "the decline recorded its per-clone key" true \
  "$(git -C "$REPO" config --local --get checks.guardrails.pre-commit-content.declined)"
expect "every entry declined keeps the row quiet" "" "$(run_row s2)"

echo "git-hooks-notice: $PASS passed, $FAIL failed"
((FAIL == 0))
