#!/usr/bin/env bash
# test-scope: .github/scripts/pr-require-checks/resolve-linux-hook-budget-scope.sh
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
SCRIPT="$ROOT/.github/scripts/pr-require-checks/resolve-linux-hook-budget-scope.sh"

# shellcheck source=scripts/lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"

TMP="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP"' EXIT

mkdir -p "$TMP/repo/.github/scripts/pr-require-checks" "$TMP/repo/scripts"
cat >"$TMP/repo/.github/scripts/pr-require-checks/run-hook-time-budget.sh" <<'EOF'
#!/usr/bin/env bash
printf 'applies=%s\n' "${STUB_APPLIES:-false}" >>"$GITHUB_OUTPUT"
EOF
cat >"$TMP/repo/scripts/check-excluded-hook-jobs.sh" <<'EOF'
#!/usr/bin/env bash
printf 'plugin_hooks=%s\n' "${STUB_PLUGIN_HOOKS:-false}"
EOF
chmod +x "$TMP/repo/.github/scripts/pr-require-checks/run-hook-time-budget.sh" "$TMP/repo/scripts/check-excluded-hook-jobs.sh"

run_case() {
  : >"$TMP/out"
  (cd "$TMP/repo" && STUB_APPLIES="$1" STUB_PLUGIN_HOOKS="$2" GITHUB_OUTPUT="$TMP/out" bash "$SCRIPT")
}

if run_case false false && grep -qxF 'need_tools=false' "$TMP/out"; then
  ok "need_tools=false when both hook budget and excluded jobs skip"
else
  fail "expected need_tools=false, got $(cat "$TMP/out")"
fi

if run_case true false && grep -qxF 'need_tools=true' "$TMP/out"; then
  ok "need_tools=true when hook budget applies"
else
  fail "expected need_tools=true on applies=true, got $(cat "$TMP/out")"
fi

if run_case false true && grep -qxF 'need_tools=true' "$TMP/out"; then
  ok "need_tools=true when excluded plugin hooks apply"
else
  fail "expected need_tools=true on plugin_hooks=true, got $(cat "$TMP/out")"
fi

test_harness::report
