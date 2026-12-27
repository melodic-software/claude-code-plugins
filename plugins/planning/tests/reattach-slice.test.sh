#!/usr/bin/env bash
# test-scope: plugins/planning/skills/*/SKILL.md
set -uo pipefail

PLUGIN_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

# shellcheck source=../lib/test-ok-fail.sh
source "$PLUGIN_DIR/lib/test-ok-fail.sh"

slice=""
tail=""
load_hub() {
  local hub="$PLUGIN_DIR/skills/$1/SKILL.md"
  slice="$(head -c 20000 "$hub")"
  tail=""
  if [[ "$(wc -c <"$hub" | tr -d ' ')" -gt 20000 ]]; then
    tail="$(tail -c +20001 "$hub")"
  fi
}

assert_gate() {
  local phrase="$1"
  if [[ "$slice" == *"$phrase"* && "$tail" != *"$phrase"* ]]; then
    ok "inside the re-attach slice: $phrase"
  else
    fail "not confined to the re-attach slice: $phrase"
  fi
}

load_hub plan
assert_gate 'or `PLAN.md` records `Design: none (Tier C: <reason>)`'
assert_gate 'Only under `auto`, skip Step 3 if `plan-panel` already synthesized the draft with at least 1 judge.'
assert_gate 'Hard-to-reverse decisions escalate early'
assert_gate 'Route a phase to an agent team only when'
assert_gate '### Step 4.7: Outcome gate'
assert_gate 'The gate does not vanish when no human is present.'
assert_gate 'dispatch a fresh-context plan-reviewer sub-agent'
assert_gate '### Step 5: Present for Approval'
assert_gate 'The plan is a proposal, not a commitment.'

load_hub prd
assert_gate 'check the request against the trigger conditions'
assert_gate 'If it matches a skip condition, stop and tell the user'
assert_gate 'never silently overwrite it'
assert_gate 'Do not auto-clear or auto-invoke.'
assert_gate 'ask one question'

load_hub design
assert_gate 'Never autonomously decide design.'
assert_gate 'is withheld, recorded as a `deferred` thread'
assert_gate 'record `Design: none (Tier C: <reason>)` in `PLAN.md`'
assert_gate $'A Tier B early exit must produce\n`design-resolution.md` with its type sketch'
assert_gate '## Handoff gate (`handoff` action)'
assert_gate 'This skill carries no gate criteria of its own'

load_hub interview
assert_gate '## Gates'
assert_gate "**The user's decisions are never synthesized.**"
assert_gate '**A gap during `lock` synthesis halts the run.**'
assert_gate '**The register gate runs before the contract locks.**'
assert_gate 'Full rule: [`context/confirm.md`](context/confirm.md) "Register gate".'
assert_gate '**The confirmation gate holds the contract until the user confirms.**'
assert_gate '**The Brief is cross-checked once it exists.**'

if grep -q '^## Execution-shape analysis$' "$PLUGIN_DIR/skills/plan/context/plan-template.md"; then
  ok 'step 4.5 analysis lives in the plan template'
else
  fail 'step 4.5 analysis lives in the plan template'
fi

echo "PASS=$PASS FAIL=$FAIL"
[[ "$FAIL" -eq 0 ]]
