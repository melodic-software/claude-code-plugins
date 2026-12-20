#!/usr/bin/env bash
# test-scope: plugins/harness-config/skills/audit-instructions/scripts/instruction-inventory.py plugins/harness-config/skills/audit-instructions/reference/deterministic-promotion.md
set -uo pipefail

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2
SCRIPT="$DIR/instruction-inventory.py"
ROOT="$(git -C "$DIR" rev-parse --show-toplevel 2>/dev/null || true)"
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
assert_eq() {
  if [[ "$2" == "$3" ]]; then pass "$1"; else fail "$1" "expected [$2], actual [$3]"; fi
}

# --- Fixture 1: all instruction file kinds, gitignored dir, and unresolvable ecosystem ---
REPO="$TMP/inv-repo"
mkdir -p "$REPO/.claude/rules" "$REPO/ignored-clone" "$REPO/docs/conventions" "$REPO/src"
g() { git -C "$REPO" -c user.name=t -c user.email=t@example.invalid -c commit.gpgsign=false "$@"; }
g init -q -b main

printf 'ignored-clone/\n' >"$REPO/.gitignore"
printf '# Agents\n' >"$REPO/AGENTS.md"
printf '# Claude\n' >"$REPO/CLAUDE.md"
printf '# Gemini\n' >"$REPO/GEMINI.md"
printf '# Rule\n' >"$REPO/.claude/rules/style.md"
printf '# Custom\n' >"$REPO/CUSTOM_INSTRUCTIONS.md"
cat >"$REPO/docs/conventions/instructions.yaml" <<'EOF'
instruction_files:
  - CUSTOM_INSTRUCTIONS.md
EOF
printf 'print("hello")\n' >"$REPO/src/app.py"
printf '# Ignored\n' >"$REPO/ignored-clone/AGENTS.md"
printf '# Ignored\n' >"$REPO/ignored-clone/CLAUDE.md"

g add .gitignore AGENTS.md CLAUDE.md GEMINI.md .claude/rules/style.md CUSTOM_INSTRUCTIONS.md docs/conventions/instructions.yaml src/app.py
g commit -q -m init

raw_inv="$(python3 "$SCRIPT" --repo "$REPO" --raw-inventory)"
rc=$?
assert_eq "raw inventory exits 0" "0" "$rc"

paths="$(printf '%s' "$raw_inv" | python3 -c 'import json,sys; print(",".join(i["path"] for i in json.load(sys.stdin)["instruction_files"]))')"
assert_eq "discovers AGENTS.md, CLAUDE.md, GEMINI.md, .claude/rules/**, and consumer-declared files while skipping gitignored dir" \
  ".claude/rules/style.md,AGENTS.md,CLAUDE.md,CUSTOM_INSTRUCTIONS.md,GEMINI.md" "$paths"

gap_codes="$(printf '%s' "$raw_inv" | python3 -c 'import json,sys; print(",".join(g["code"] for g in json.load(sys.stdin)["gaps"]))')"
assert_eq "unresolvable ecosystem emits ecosystem-unresolved gap" "ecosystem-unresolved" "$gap_codes"

inv_env="$TMP/inv-envelope.json"
python3 "$SCRIPT" --repo "$REPO" --json --unattended >"$inv_env"
assert_eq "inventory --json --unattended exits 0" "0" "$?"
assert_eq "inventory leaves target repo clean" "" "$(git -C "$REPO" status --porcelain)"
if command -v check-jsonschema >/dev/null 2>&1 && [[ -f "$SCHEMA" ]]; then
  if check-jsonschema --schemafile "$SCHEMA" "$inv_env" >/dev/null 2>&1; then
    pass "inventory candidate-handoff/v1 validates against schema"
  else
    fail "inventory candidate-handoff/v1 validates against schema" "$(check-jsonschema --schemafile "$SCHEMA" "$inv_env" 2>&1)"
  fi
fi

# --- Fixture 2: #20911 three Demo scenarios ---
PROMO="$TMP/promo-repo"
mkdir -p "$PROMO"
gp() { git -C "$PROMO" -c user.name=t -c user.email=t@example.invalid -c commit.gpgsign=false "$@"; }
gp init -q -b main
printf '[lint]\nselect = ["E"]\n' >"$PROMO/ruff.toml"
cat >"$PROMO/AGENTS.md" <<'EOF'
# Project rules

- All filenames must use kebab-case and indent with 2 spaces instead of tabs.
- Keep modules cohesive and prefer clear abstractions over premature generalization.
- Never run rm -rf / or force-push to main without explicit confirmation.
EOF
gp add ruff.toml AGENTS.md
gp commit -q -m init

promo_env="$TMP/promo-envelope.json"
python3 "$SCRIPT" --repo "$PROMO" --promote --json --unattended >"$promo_env"
assert_eq "--promote --json --unattended exits 0" "0" "$?"

promo_summary="$(
  python3 - "$promo_env" <<'PY'
import json, sys
doc = json.load(open(sys.argv[1]))
rows = [(c["metrics"]["target_rung"], c["metrics"]["prose_lines_to_delete"], c["human_gated"]) for c in doc["candidates"]]
print(json.dumps(rows))
PY
)"
assert_eq "promotes mechanical rule to linter/formatter, leaves judgment rule in prose, places pre-exec block on harness-hook" \
  '[["linter-formatter-static-analysis", [3], true], ["harness-hook", [5], true]]' \
  "$promo_summary"

if command -v check-jsonschema >/dev/null 2>&1 && [[ -f "$SCHEMA" ]]; then
  if check-jsonschema --schemafile "$SCHEMA" "$promo_env" >/dev/null 2>&1; then
    pass "promote candidate-handoff/v1 validates against schema"
  else
    fail "promote candidate-handoff/v1 validates against schema" "$(check-jsonschema --schemafile "$SCHEMA" "$promo_env" 2>&1)"
  fi
fi

# --- Performance budget (< 3000 ms on this repository) ---
if [[ -n "$ROOT" && -d "$ROOT" ]]; then
  repo_env="$TMP/this-repo.json"
  python3 "$SCRIPT" --repo "$ROOT" --json --unattended >"$repo_env"
  rc=$?
  assert_eq "runs cleanly on this repository" "0" "$rc"
  elapsed="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["elapsed_ms"])' "$repo_env")"
  if [[ "$elapsed" -lt 3000 ]]; then
    pass "completes in under 3 seconds on this repository (${elapsed}ms)"
  else
    fail "completes in under 3 seconds on this repository" "took ${elapsed}ms"
  fi
  if command -v check-jsonschema >/dev/null 2>&1 && [[ -f "$SCHEMA" ]]; then
    if check-jsonschema --schemafile "$SCHEMA" "$repo_env" >/dev/null 2>&1; then
      pass "this-repository envelope validates against candidate-handoff.schema.json"
    else
      fail "this-repository envelope validates against candidate-handoff.schema.json" "$(check-jsonschema --schemafile "$SCHEMA" "$repo_env" 2>&1)"
    fi
  fi
fi

printf '%d cases, %d failed\n' "$CASE_NUM" "$FAILED"
exit $((FAILED > 0 ? 1 : 0))
