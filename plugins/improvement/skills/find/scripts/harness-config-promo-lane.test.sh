#!/usr/bin/env bash
# test-scope: plugins/improvement/skills/find/context/delegation-funnel.md plugins/harness-config/skills/audit-instructions/scripts/instruction-inventory.py docs/contracts/candidate-handoff/candidate-handoff.schema.json
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2
ROOT="$(git -C "$DIR" rev-parse --show-toplevel 2>/dev/null || true)"
FUNNEL="$DIR/../context/delegation-funnel.md"
INV="$ROOT/plugins/harness-config/skills/audit-instructions/scripts/instruction-inventory.py"
SCHEMA="$ROOT/docs/contracts/candidate-handoff/candidate-handoff.schema.json"

TMP="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP"' EXIT

CASE_NUM=0
FAILED=0
pass() {
  CASE_NUM=$((CASE_NUM + 1))
  printf 'PASS: %s\n' "$1"
}
fail() {
  CASE_NUM=$((CASE_NUM + 1))
  FAILED=$((FAILED + 1))
  printf 'FAIL: %s\n  %s\n' "$1" "$2"
}

if grep -q 'instruction-inventory.py --promote --repo' "$FUNNEL" && grep -q 'deterministic-promotion' "$FUNNEL"; then
  pass "delegation-funnel.md wires harness-config deterministic-promotion as a Stage 1 lane"
else
  fail "delegation-funnel.md wires harness-config deterministic-promotion as a Stage 1 lane" "missing Stage 1 entry"
fi

# shellcheck disable=SC2016 # literal Markdown backticks in pattern
if grep -q 'when `harness-config` is absent or disabled, skip and record a `gap:`' "$FUNNEL"; then
  pass "delegation-funnel.md skips with recorded gap when harness-config is disabled"
else
  fail "delegation-funnel.md skips with recorded gap when harness-config is disabled" "missing gap fallback"
fi

fx_git() { git -C "$FIX_REPO" -c user.name=t -c user.email=t@example.invalid -c commit.gpgsign=false "$@"; }

if [[ -f "$INV" ]]; then
  FIX_REPO="$TMP/promo-fixture"
  mkdir -p "$FIX_REPO"
  fx_git init -q -b main
  printf '[lint]\nselect = ["E"]\n' >"$FIX_REPO/ruff.toml"
  printf '# Rules\n\n- Indent with 2 spaces instead of tabs.\n' >"$FIX_REPO/AGENTS.md"
  fx_git add ruff.toml AGENTS.md
  fx_git commit -q -m init
  out="$TMP/promo.json"
  python3 "$INV" --promote --repo "$FIX_REPO" --json --unattended >"$out"
  rc=$?
  if [[ "$rc" -eq 0 ]]; then
    pass "Stage 1 deterministic-promotion lane runs cleanly on fixture repository"
  else
    fail "Stage 1 deterministic-promotion lane runs cleanly on fixture repository" "exit $rc"
  fi
  ver="$(python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); print(d["schema_version"])' "$out")"
  if [[ "$ver" == "candidate-handoff/v1" ]]; then
    pass "Stage 1 lane emits candidate-handoff/v1 unchanged in shape"
  else
    fail "Stage 1 lane emits candidate-handoff/v1 unchanged in shape" "got $ver"
  fi
  if command -v check-jsonschema >/dev/null 2>&1; then
    if err="$(check-jsonschema --schemafile "$SCHEMA" "$out" 2>&1)"; then
      pass "Stage 1 lane output validates against candidate-handoff.schema.json"
    else
      fail "Stage 1 lane output validates against candidate-handoff.schema.json" "$err"
    fi
  else
    printf 'SKIP: check-jsonschema not installed; the lane output schema case did not run\n'
  fi
else
  fail "Stage 1 lane script exists" "no file at $INV"
fi

printf '%d cases, %d failed\n' "$CASE_NUM" "$FAILED"
exit $((FAILED > 0 ? 1 : 0))
