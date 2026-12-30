#!/usr/bin/env bash
# test-scope: .github/scripts/pr-require-checks/resolve-linux-hook-budget-scope.sh scripts/lib/standards-cache.sh
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
SCRIPT="$ROOT/.github/scripts/pr-require-checks/resolve-linux-hook-budget-scope.sh"

# shellcheck source=scripts/lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"

TMP="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP"' EXIT

mkdir -p "$TMP/repo/.github/scripts/pr-require-checks" "$TMP/repo/scripts/lib"
cp "$ROOT/scripts/lib/standards-cache.sh" "$ROOT"/scripts/lib/standards-cache-*.awk "$TMP/repo/scripts/lib/" || exit 2
cat >"$TMP/repo/.github/scripts/pr-require-checks/resolve-hook-times-scope.sh" <<'EOF'
#!/usr/bin/env bash
printf 'applies=%s\n' "${STUB_APPLIES:-false}" >>"$GITHUB_OUTPUT"
EOF
cat >"$TMP/repo/scripts/check-excluded-hook-jobs.sh" <<'EOF'
#!/usr/bin/env bash
printf 'plugin_hooks=%s\n' "${STUB_PLUGIN_HOOKS:-false}"
EOF
chmod +x "$TMP/repo/.github/scripts/pr-require-checks/resolve-hook-times-scope.sh" "$TMP/repo/scripts/check-excluded-hook-jobs.sh"

run_case() {
  : >"$TMP/out"
  printf '%s\n' "${3:-}" >"$TMP/repo/lefthook.yml"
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

if run_case false false $'pre-commit:\n  exclude_tags: [standards-typos]' && grep -qxF 'need_tools=true' "$TMP/out"; then
  ok "pre-commit exclusions need tools even when no hook files changed"
else
  fail "expected need_tools=true for a pre-commit exclusion, got $(cat "$TMP/out")"
fi

if run_case false false $'pre-push:\n  exclude_tags: [standards-pre-push-shellcheck]' && grep -qxF 'need_tools=false' "$TMP/out"; then
  ok "pre-push exclusions alone do not need pre-commit tools"
else
  fail "expected need_tools=false for a pre-push exclusion, got $(cat "$TMP/out")"
fi

test_harness::report
