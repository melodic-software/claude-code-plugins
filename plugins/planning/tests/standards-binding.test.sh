#!/usr/bin/env bash
set -uo pipefail

PLUGIN_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ARCHITECT="$PLUGIN_DIR/skills/plan/SKILL.md"
CREATE="$PLUGIN_DIR/skills/plan/context/create.md"
SETUP="$PLUGIN_DIR/skills/setup/SKILL.md"
TEMPLATE="$PLUGIN_DIR/skills/plan/context/plan-template.md"
REVIEWER="$PLUGIN_DIR/skills/plan/context/plan-reviewer.md"

# shellcheck source=../lib/test-ok-fail.sh
source "$PLUGIN_DIR/lib/test-ok-fail.sh"

count=$(grep -c "^### Ground in consumer standards" "$CREATE")
if [[ "$count" -eq 1 ]]; then
  ok "plan context/create.md carries exactly one grounding heading"
else
  fail "expected exactly 1 '### Ground in consumer standards' in plan context/create.md, got $count"
fi

first_line() { grep -n "$1" "$CREATE" | cut -d: -f1 | head -1; }

step2=$(first_line "^## Step 2: Formulate the Plan")
step3=$(first_line "^## Step 3:")
ground=$(first_line "^### Ground in consumer standards")
if [[ -n "$step2" && -n "$step3" && -n "$ground" && "$ground" -gt "$step2" && "$ground" -lt "$step3" ]]; then
  ok "grounding heading sits inside Step 2 (line $ground, between $step2 and $step3)"
else
  fail "grounding heading not inside Step 2 (step2=$step2 ground=$ground step3=$step3)"
fi

for f in "$ARCHITECT" "$SETUP"; do
  if grep -q "reference/standards-contract.md" "$f"; then
    ok "binding reference present in ${f#"$PLUGIN_DIR/"}"
  else
    fail "missing reference/standards-contract.md in ${f#"$PLUGIN_DIR/"}"
  fi
done

if grep -q "Resolution ladder" "$ARCHITECT"; then
  ok "plan SKILL.md points at the binding's Resolution ladder section"
else
  fail "plan SKILL.md lost its pointer to the binding's Resolution ladder section"
fi
for phrase in "present at the resolution root" "exit without interview"; do
  hits=$(grep -l "$phrase" "$ARCHITECT" "$SETUP" 2>/dev/null || true)
  if [[ -z "$hits" ]]; then
    ok "no restated contract phrasing: '$phrase'"
  else
    fail "contract phrasing '$phrase' restated in: $hits"
  fi
done

if grep -q "Standards grounding" "$TEMPLATE"; then
  ok "plan template carries the Standards grounding element"
else
  fail "plan template lost the Standards grounding element"
fi
if grep -q "standards sections loaded" "$REVIEWER"; then
  ok "plan reviewer carries the standards-citation axis"
else
  fail "plan reviewer lost the standards-citation axis"
fi

echo
echo "PASS=$PASS FAIL=$FAIL"
[[ "$FAIL" -eq 0 ]]
