#!/usr/bin/env bash
# test-scope: plugins/harness-config/skills/audit-instructions/scripts/instruction-inventory.py plugins/harness-config/skills/audit-instructions/reference/deterministic-promotion.md
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2
SCRIPT="$DIR/instruction-inventory.py"
ROOT="$(git -C "$DIR" rev-parse --show-toplevel 2>/dev/null || true)"
SCHEMA="$ROOT/schemas/candidate-handoff/candidate-handoff.schema.json"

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

CFG_INV="$TMP/cfg-inv-repo"
mkdir -p "$CFG_INV/config"
git -C "$CFG_INV" init -q -b main
printf '# Config Custom\n' >"$CFG_INV/CONFIG_CUSTOM.md"
printf 'instruction_files:\n  - CONFIG_CUSTOM.md\n' >"$CFG_INV/config/instructions.yaml"
git -C "$CFG_INV" add CONFIG_CUSTOM.md config/instructions.yaml
git -C "$CFG_INV" -c user.name=t -c user.email=t@example.invalid -c commit.gpgsign=false commit -q -m init
assert_eq "config/*.yaml consumer-declared instruction files are discovered" "CONFIG_CUSTOM.md" \
  "$(python3 "$SCRIPT" --repo "$CFG_INV" --raw-inventory | python3 -c 'import json,sys; print(*[f["path"] for f in json.load(sys.stdin)["instruction_files"]])')"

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
- Always keep functions maintainable and use 2 spaces in inline examples.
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
assert_eq "promotes mechanical rule to linter/formatter, leaves judgment and inflected-judgment rules in prose, places pre-exec block on harness-hook" \
  '[["linter-formatter-static-analysis", [3], true], ["harness-hook", [5], true]]' \
  "$promo_summary"

if command -v check-jsonschema >/dev/null 2>&1 && [[ -f "$SCHEMA" ]]; then
  if check-jsonschema --schemafile "$SCHEMA" "$promo_env" >/dev/null 2>&1; then
    pass "promote candidate-handoff/v1 validates against schema"
  else
    fail "promote candidate-handoff/v1 validates against schema" "$(check-jsonschema --schemafile "$SCHEMA" "$promo_env" 2>&1)"
  fi
fi

elapsed="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["elapsed_ms"])' "$promo_env")"
if [[ "$elapsed" -lt 3000 ]]; then
  pass "completes in under 3 seconds (${elapsed}ms)"
else
  fail "completes in under 3 seconds" "took ${elapsed}ms"
fi

CRED_REPO="$TMP/cred-repo"
mkdir -p "$CRED_REPO"
gc() { git -C "$CRED_REPO" -c user.name=t -c user.email=t@example.invalid -c commit.gpgsign=false "$@"; }
gc init -q -b main
gc remote add origin "https://user:tok_example_sentinel@git.example.com/project.git"
printf '# Rules\n' >"$CRED_REPO/AGENTS.md"
gc add AGENTS.md
gc commit -q -m init
cred_env="$TMP/cred-envelope.json"
python3 "$SCRIPT" --repo "$CRED_REPO" --json --unattended >"$cred_env"
assert_eq "credentialed single-segment remote exits 0" "0" "$?"
cred_repo_id="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["repo"])' "$cred_env")"
if [[ "$cred_repo_id" != *"@"* && "$cred_repo_id" != *"tok_example_sentinel"* ]]; then
  pass "credentialed single-segment remote strips userinfo and token from repo ($cred_repo_id)"
else
  fail "credentialed single-segment remote strips userinfo and token from repo" "leaked into [$cred_repo_id]"
fi
assert_eq "credentialed single-segment remote normalizes to host/project" "git.example.com/project" "$cred_repo_id"

gc remote set-url origin "git@github.com:acme-org/sample-repo.git"
scp_repo_id="$(python3 "$SCRIPT" --repo "$CRED_REPO" --json --unattended | python3 -c 'import json,sys; print(json.load(sys.stdin)["repo"])')"
assert_eq "scp-style remote extracts owner/repo without userinfo" "acme-org/sample-repo" "$scp_repo_id"

FENCED="$TMP/fenced"
mkdir -p "$FENCED"
printf '~~~~md\n~~~\nAlways use kebab-case file names.\n~~~~\nAlways use snake_case file names.\n' >"$FENCED/AGENTS.md"
assert_eq "a shorter fence line inside a longer fence does not close it" "5" \
  "$(python3 "$SCRIPT" --repo "$FENCED" --json --promote | python3 -c 'import json,sys; print(*[c["locations"][0]["line"] for c in json.load(sys.stdin)["candidates"]])')"

gc checkout -q -b other
printf 'Always use snake_case file names.\n' >"$CRED_REPO/AGENTS.md"
gc commit -q -am other
gc checkout -q main
printf 'Always use kebab-case file names.\n' >"$CRED_REPO/AGENTS.md"
gc commit -q -am main
gc merge -q other >/dev/null 2>&1
assert_eq "a conflicted file is listed once" "AGENTS.md" \
  "$(python3 "$SCRIPT" --repo "$CRED_REPO" --raw-inventory | python3 -c 'import json,sys; print(*[f["path"] for f in json.load(sys.stdin)["instruction_files"]])')"

AUTO_REPO="$TMP/auto-eco"
mkdir -p "$AUTO_REPO"
printf 'print(1)\n' >"$AUTO_REPO/app.py"
printf '{"conventions":{"ecosystems":{"python":{"check-cmd":"ruff check"}}}}\n' >"$AUTO_REPO/automation.json"
assert_eq "automation.json#conventions.ecosystems satisfies ecosystem discovery" "automation.json#conventions.ecosystems.python" \
  "$(python3 "$SCRIPT" --repo "$AUTO_REPO" --raw-inventory | python3 -c 'import json,sys; print(*json.load(sys.stdin)["existing_checks"]["ecosystem_records"])')"
assert_eq "automation.json#conventions.ecosystems avoids ecosystem-unresolved gap" "" \
  "$(python3 "$SCRIPT" --repo "$AUTO_REPO" --raw-inventory | python3 -c 'import json,sys; print(*[g["code"] for g in json.load(sys.stdin)["gaps"] if g["code"] == "ecosystem-unresolved"])')"

printf '%d cases, %d failed\n' "$CASE_NUM" "$FAILED"
exit $((FAILED > 0 ? 1 : 0))
