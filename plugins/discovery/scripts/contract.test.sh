#!/usr/bin/env bash
# test-scope: plugins/discovery/*.md plugins/discovery/*.json
# Single-quoted `$ARGUMENTS` strings are literal prose or regex under test.
# shellcheck disable=SC2016
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

# shellcheck source=../lib/test-helpers.sh
source "$SCRIPT_DIR/../lib/test-helpers.sh"

surface() {
  find "$PLUGIN_ROOT" -type f \( -name '*.md' -o -name '*.json' \) \
    ! -name 'CHANGELOG.md' \
    ! -path '*/.claude-plugin/*' |
    sort
}

assert_absent() {
  local label="$1" pattern="$2" hits
  hits="$(surface | xargs grep -nEI -- "$pattern" 2>/dev/null)"
  if [[ -z "$hits" ]]; then
    pass "$label"
  else
    fail "$label — $(printf '%s\n' "$hits" | wc -l | tr -d ' ') hit(s)"
    printf '%s\n' "$hits" | sed 's|^'"$PLUGIN_ROOT"'/|       |' >&2
  fi
}

assert_present() {
  local label="$1" file="$2" pattern="$3"
  if [[ -f "$PLUGIN_ROOT/$file" ]] && grep -qEI -- "$pattern" "$PLUGIN_ROOT/$file"; then
    pass "$label"
  else
    fail "$label — no match for /$pattern/ in $file"
  fi
}

assert_absent_in() {
  local label="$1" file="$2" pattern="$3"
  if grep -qE -- "$pattern" "$PLUGIN_ROOT/$file"; then
    fail "$label"
  else
    pass "$label"
  fi
}

printf '# discovery contract test\n\n'

assert_absent 'no file asserts $ARGUMENTS substitutes to the empty string' \
  'substitutes to the (\*\*)?empty string'
assert_absent 'no file asserts $ARGUMENTS reaches a preloaded body as the empty string' \
  'reaches a preloaded skill body as the empty string'
assert_absent 'no evals entry grades against "empty under preload"' \
  'is empty under preload'
assert_absent 'no file asserts $ARGUMENTS is empty under dispatch' \
  '\$ARGUMENTS. is empty'
assert_absent 'no evals criterion asserts what does or does not reach a preloaded skill' \
  'reaches a preloaded skill'

assert_absent 'no monorepo-path pointer to the agent definitions' \
  '(^|[^/])plugins/discovery/agents/'

baseline_files="$(surface | xargs grep -lE 'mkdir -p' 2>/dev/null | sed 's|^'"$PLUGIN_ROOT"'/||' | sort | tr '\n' ' ')"
if [[ "$baseline_files" == "reference/parent-contract.md skills/research/SKILL.md " ]]; then
  pass 'the pre-dispatch baseline command lives only in the contract and the research hub'
else
  fail "the pre-dispatch baseline command lives only in the contract and the research hub — found in: $baseline_files"
fi
assert_present 'the baseline home states a PowerShell form' \
  'reference/parent-contract.md' 'New-Item'

fenced_blocks() {
  awk -v lang="$2" -v start="$3" -v want="${4:-1}" '
    $0 == start { inside = 1; next }
    inside && /^## / { exit }
    inside && $0 == "```" lang { seen++; fence = (seen == want); next }
    fence && $0 == "```" { exit }
    fence { sub(/[[:space:]]+#.*$/, ""); if ($0 !~ /^#/ && $0 != "") print }
  ' "$1"
}
contract="$PLUGIN_ROOT/reference/parent-contract.md"
hub="$PLUGIN_ROOT/skills/research/SKILL.md"
want_envelope="$(
  fenced_blocks "$contract" text '## The pre-dispatch envelope'
  fenced_blocks "$contract" text '## The pre-dispatch envelope' 2
)"
hub_envelope_heading='## Pre-dispatch envelope and baseline'
got_envelope="$(fenced_blocks "$hub" text "$hub_envelope_heading")"
if [[ -n "$want_envelope" && "$want_envelope" == "$got_envelope" ]]; then
  pass 'the research hub envelope matches the contract envelope'
else
  fail 'the research hub envelope matches the contract envelope'
  diff <(printf '%s\n' "$want_envelope") <(printf '%s\n' "$got_envelope") | sed 's/^/       /' >&2
fi
for lang in bash powershell; do
  want="$(fenced_blocks "$contract" "$lang" '## The pre-dispatch baseline' | sed 's/<explore|research|trace-intent>/research/g')"
  got="$(fenced_blocks "$hub" "$lang" "$hub_envelope_heading")"
  if [[ -n "$want" && "$want" == "$got" ]]; then
    pass "the research hub $lang baseline matches the contract"
  else
    fail "the research hub $lang baseline matches the contract"
    diff <(printf '%s\n' "$want") <(printf '%s\n' "$got") | sed 's/^/       /' >&2
  fi
done

assert_absent 'no file prescribes discard-instead-of-resume' \
  'discards the partial slice rather than resuming'
assert_absent 'no file back-references a discard-rather-than-resume rule' \
  'truncation rule discards rather than resumes'
assert_present 'the ordering is stated once, in the parent contract' \
  'reference/parent-contract-verification.md' 'Resume first'

assert_present 'the research parent-obligation table carries a Memory root row' \
  'skills/research/context/dispatch.md' '^\| Memory root \|'
assert_present 'the parent contract ships a literal envelope template' \
  'reference/parent-contract.md' 'Memory root:'
assert_present 'the parent contract ships a research Source breadth line' \
  'reference/parent-contract.md' 'Source breadth:'
assert_present 'the research parent-obligation table carries a Source breadth row' \
  'skills/research/context/dispatch.md' '^\| Source breadth \|'

assert_present 'research argument-hint shows the breadth token' \
  'skills/research/SKILL.md' '^argument-hint: "\[breadth=low\|medium\]'
assert_present 'research SKILL.md states breadth narrows and never widens' \
  'skills/research/SKILL.md' '^\*\*`breadth=` narrows, never widens\.\*\*'
assert_present 'the parent contract defines the Budget: vocabulary once' \
  'reference/parent-contract.md' '^### `Budget:` vocabulary$'
for word in low medium full; do
  assert_present "the Budget: vocabulary maps $word to an Effort row" \
    'reference/parent-contract.md' "^\| \`$word\` \| \`(low|medium|high)\`"
done
assert_present 'the parent contract envelope opens Budget: with the vocabulary' \
  'reference/parent-contract.md' '^Budget: <low\|medium\|full>'

assert_present 'the discipline file carries the per-gap fan-out recipe' \
  'skills/research/context/discipline.md' '^## Per-gap fan-out \(Phase 2\)$'
assert_present 'research Phase 2 names the per-gap fan-out step' \
  'skills/research/SKILL.md' '^\*\*Fan out per gap when nesting is available\.\*\*'
assert_present 'the researcher body points at the per-gap fan-out' \
  'agents/researcher.md' 'Per-gap fan-out \(Phase 2\)'
assert_present 'the deep tier hands shared-claim gaps to the per-gap fan-out' \
  'skills/research/context/deep-tier.md' 'Per-gap fan-out \(Phase 2\)'
for site in agents/researcher.md skills/research/context/discipline.md skills/research/context/phases.md; do
  assert_present "the per-gap fan-out threshold reads two or more numbered gaps in $site" \
    "$site" 'two or more( numbered)?$|two or more numbered gaps'
done
assert_absent 'no fan-out threshold reads 3 or more gaps' \
  '(3|three) or more( numbered( gaps)?)?$|(3|three) or more numbered gaps'

assert_present 'the deep tier points Budget: at the parent-contract vocabulary' \
  'skills/research/context/deep-tier.md' 'parent-contract\.md.*"`Budget:` vocabulary"'
assert_present 'the deep tier names the verifier, its write-back and the cost skip' \
  'skills/research/context/deep-tier.md' 'discovery:research-verifier`.*`verification:` write-back.*`skipped \(cost\)`'

root_rules="$(surface | grep -v '/skills/setup/SKILL.md$' | xargs grep -nEI 'Bash\(\$\{CLAUDE_PLUGIN_ROOT\}' 2>/dev/null)"
if [[ -z "$root_rules" ]]; then
  pass 'no Bash permission rule is written with ${CLAUDE_PLUGIN_ROOT} outside the setup rule list'
else
  fail 'no Bash permission rule is written with ${CLAUDE_PLUGIN_ROOT} outside the setup rule list'
  printf '%s\n' "$root_rules" | sed 's|^'"$PLUGIN_ROOT"'/|       |' >&2
fi
assert_present 'setup renders the gate allow rules from the substituted root' \
  'skills/setup/SKILL.md' '^   Bash\("\$\{CLAUDE_PLUGIN_ROOT\}/scripts/check-dispatch-artifact\.sh" \*\)$'
assert_absent 'no gate allow rule wildcards the version segment' \
  'discovery/\*/scripts/check-'
assert_absent_in 'setup has no step that writes the gate allow rules to user settings' \
  'skills/setup/SKILL.md' 'Offer the gate allow rules'
assert_absent 'no file says setup apply offers the gate allow rules' \
  'setup apply` (offers|writes) (the )?(gate|allow|permission)|setup apply.{0,40}allow rules'
frontmatter_grants="$(surface | xargs grep -nEI '^allowed-tools:' 2>/dev/null |
  grep -vE '/skills/research/SKILL\.md:[0-9]+:allowed-tools: \["Workflow\(discovery:research-sweep\)"\]$')"
if [[ -z "$frontmatter_grants" ]]; then
  pass 'no skill declares allowed-tools beyond the research-sweep launch (the un-run case is stated instead)'
else
  fail 'no skill declares allowed-tools beyond the research-sweep launch (the un-run case is stated instead)'
  printf '%s\n' "$frontmatter_grants" >&2
fi
assert_present 'research grants only the named research-sweep workflow' \
  'skills/research/SKILL.md' '^allowed-tools: \["Workflow\(discovery:research-sweep\)"\]$'
assert_present 'the un-run case is stated' \
  'reference/parent-contract-verification.md' 'could not run'
assert_present 'pre-flight probes gate invocability before routing' \
  'reference/parent-contract-verification.md' 'Pre-flight'
assert_present 'dispatch artifact probe is scoped to the dispatched route' \
  'reference/parent-contract-verification.md' 'Inline explore'
assert_present 'explore does not halt legitimate inline on an unavailable dispatch gate' \
  'skills/explore/SKILL.md' 'does not owe that script'
assert_present 'inline is not an escape hatch for an un-runnable gate' \
  'skills/research/SKILL.md' 'Not an escape-hatch reason'
assert_present 'research keeps coverage fail-closed on the inline path' \
  'skills/research/SKILL.md' 'before an \*\*inline\*\* research run'
assert_present 'criterion 11 fails closed when the script cannot run' \
  'skills/research/SKILL.md' 'could not run at all is the same FAIL'
assert_present 'a non-bash coverage twin is shipped' \
  'scripts/check-coverage-complete.py' 'Python twin'
assert_present 'parent contract names the Python twin' \
  'reference/parent-contract-verification.md' 'check-coverage-complete.py'

turns_of() { grep -m1 -E '^maxTurns:' "$PLUGIN_ROOT/agents/$1.md" | tr -dc '0-9'; }
contract_turns="$(grep -m1 -oE 'Every producing worker definition here \([^)]*\) sets `maxTurns: [0-9]+`' \
  "$PLUGIN_ROOT/reference/parent-contract-verification.md" | grep -oE 'maxTurns: [0-9]+' | tr -dc '0-9')"
verifier_contract_turns="$(grep -m1 -oE 'read-only `research-verifier` sets `maxTurns: [0-9]+`' \
  "$PLUGIN_ROOT/reference/parent-contract-verification.md" | grep -oE 'maxTurns: [0-9]+' | tr -dc '0-9')"
for agent in explorer researcher intent-tracer; do
  agent_turns="$(turns_of "$agent")"
  if [[ -n "$contract_turns" && "$agent_turns" == "$contract_turns" ]]; then
    pass "$agent maxTurns ($agent_turns) equals the parent contract's value ($contract_turns)"
  else
    fail "$agent maxTurns (${agent_turns:-unset}) equals the parent contract's value (${contract_turns:-unset})"
  fi
done
verifier_turns="$(turns_of research-verifier)"
if [[ -n "$verifier_contract_turns" && "$verifier_turns" == "$verifier_contract_turns" ]]; then
  pass "research-verifier maxTurns ($verifier_turns) equals the parent contract's value ($verifier_contract_turns)"
else
  fail "research-verifier maxTurns (${verifier_turns:-unset}) equals the parent contract's value (${verifier_contract_turns:-unset})"
fi
assert_present 'research-verifier pins the verdict tier: model opus' \
  'agents/research-verifier.md' '^model: opus$'
assert_present 'research-verifier pins the verdict tier: effort high' \
  'agents/research-verifier.md' '^effort: high$'

hub_words="$(wc -w <"$PLUGIN_ROOT/skills/research/SKILL.md" | tr -d ' ')"
spoke_words="$(cat "$PLUGIN_ROOT/skills/research/context/discipline.md" "$PLUGIN_ROOT/skills/research/context/discipline-protocols.md" | wc -w | tr -d ' ')"
if [[ "$hub_words" -lt "$spoke_words" ]]; then
  pass "research/SKILL.md ($hub_words words) is smaller than context/discipline*.md ($spoke_words words)"
else
  fail "research/SKILL.md ($hub_words words) is NOT smaller than context/discipline*.md ($spoke_words words)"
fi

assert_in_slice() {
  local label="$1" file="$2" phrase="$3" bytes slice tail
  bytes="$(wc -c <"$PLUGIN_ROOT/$file" | tr -d ' ')"
  slice="$(head -c 20000 "$PLUGIN_ROOT/$file")"
  if [[ "$bytes" -gt 20000 ]]; then
    tail="$(tail -c +20001 "$PLUGIN_ROOT/$file")"
  else
    tail=""
  fi
  if [[ "$slice" == *"$phrase"* && "$tail" != *"$phrase"* ]]; then
    pass "$label"
  else
    fail "$label"
  fi
}
assert_in_slice 'explore outcome gate is inside the re-attach slice' \
  'skills/explore/SKILL.md' '## Outcome gate (before EXPLORE.md handoff)'
assert_in_slice 'explore acceptance gate is inside the re-attach slice' \
  'skills/explore/SKILL.md' 'Post-dispatch acceptance gate'
assert_in_slice 'research outcome gate is inside the re-attach slice' \
  'skills/research/SKILL.md' '## Outcome gate (run before presenting)'
assert_in_slice 'research owner column is inside the re-attach slice' \
  'skills/research/SKILL.md' 'Owner column governs'
assert_in_slice 'research disciplines are inside the re-attach slice' \
  'skills/research/SKILL.md' '## Disciplines'
assert_in_slice 'research last discipline is inside the re-attach slice' \
  'skills/research/SKILL.md' 'Every accepted claim follows from its sources jointly'
assert_in_slice 'research effort ceiling heading is inside the re-attach slice' \
  'skills/research/SKILL.md' '### Effort, source breadth'
assert_in_slice 'research effort ceiling sentence is inside the re-attach slice' \
  'skills/research/SKILL.md' 'The Effort row is the ceiling over discipline 8'
if [[ "$(head -c 18000 "$PLUGIN_ROOT/skills/research/SKILL.md")" == *'The Effort row is the ceiling over discipline 8: "Effort, source breadth" below.'* ]]; then
  pass 'research effort ceiling sentence keeps 2,000 bytes of headroom'
else
  fail 'research effort ceiling sentence keeps 2,000 bytes of headroom'
fi
assert_in_slice 'research topic slot is inside the re-attach slice' \
  'skills/research/SKILL.md' 'Research the following topic: $ARGUMENTS'
if grep -q '^## Phase 0:' "$PLUGIN_ROOT/skills/research/context/phases.md" &&
  grep -q '^## Exploration dimensions' "$PLUGIN_ROOT/skills/explore/reference/workflow.md"; then
  pass 'explore and research worker procedures live in the spokes'
else
  fail 'explore and research worker procedures live in the spokes'
fi
# shellcheck disable=SC2016  # literal $ARGUMENTS
if grep -qF 'Explore the following: $ARGUMENTS' "$PLUGIN_ROOT/skills/explore/SKILL.md" &&
  ! grep -qF '$ARGUMENTS' "$PLUGIN_ROOT/skills/explore/reference/workflow.md"; then
  pass 'explore scope substitution stays in SKILL.md'
else
  fail 'explore scope substitution stays in SKILL.md'
fi

assert_present 'the research description carries the deep-research triggers' \
  'skills/research/SKILL.md' "^description:.*'deep research'.*'research these N topics'"
assert_present 'the research description names the deep tier' \
  'skills/research/SKILL.md' '^description:.*deep or multi-topic asks take the deep tier'
assert_present 'research loads the deep tier from its context file' \
  'skills/research/SKILL.md' '\[context/deep-tier\.md\]\(context/deep-tier\.md\)'
assert_present 'a dispatched run never selects the deep tier' \
  'skills/research/SKILL.md' 'A dispatched or forked run never selects the deep tier'
assert_present 'the workflow availability gate observes the tool rather than settings' \
  'skills/research/context/deep-tier.md' 'Observe the tool; never infer it from settings'
assert_absent 'no surface routes to the retired research-deep skill' \
  'discovery:research-deep|skills/research-deep/'

assert_present 'the write boundary names a scratch prefix' \
  'reference/parent-contract.md' 'scratch-'
assert_present 'the write boundary assigns a cleanup owner' \
  'reference/parent-contract.md' '[Cc]leanup'

assert_absent 'no agent restates the write boundary as a closed two-destination list' \
  'exactly two permitted destinations'
assert_absent 'no agent restates the write boundary as a single destination' \
  'write destination is exactly one place'
for agent in explorer researcher intent-tracer; do
  assert_present "agents/$agent.md defers to the single write boundary" \
    "agents/$agent.md" 'single write boundary'
done

assert_absent_in 'agents/researcher.md does not embed the discipline-liveness token' \
  'agents/researcher.md' 'discovery-research-preload-4c1f9a'
assert_present 'researcher payload contract carries preload: fired|fallback' \
  'agents/researcher.md' 'preload: fired'
assert_present 'researcher early-emission checklist sets preload: beside the token' \
  'agents/researcher.md' '`preload_token` echoed, `preload:` set'
assert_present 'research SKILL.md demotes the token to file-identity' \
  'skills/research/SKILL.md' 'file-identity, \*\*not\*\* proof that preload fired'
assert_present 'research SKILL.md requires the structured preload field' \
  'skills/research/SKILL.md' 'preload: fired \| fallback'
assert_present 'research dispatch contract forbids inferring fired from the token' \
  'skills/research/context/dispatch.md' 'does not infer `fired`'
assert_present 'research evals grade matching-token-is-not-preload-proof' \
  'skills/research/evals/evals.json' 'matching-token-is-file-identity-not-preload-proof'
assert_absent_in 'agents/explorer.md does not embed the preload token' \
  'agents/explorer.md' 'discovery-explore-preload-8e2b7d'
assert_present 'explorer reads the skill body from disk when preload did not deliver it' \
  'agents/explorer.md' 'skills/explore/SKILL\.md'
assert_present 'explorer payload contract carries preload: fired|fallback' \
  'agents/explorer.md' 'preload: fired'
assert_present 'explorer early-emission checklist sets preload: beside the token' \
  'agents/explorer.md' '`preload_token` echoed, `preload:` set'
assert_present 'explorer never reports a token it Read from disk as fired' \
  'agents/explorer.md' 'Never treat a token you found by'
assert_present 'explorer write instructions require the staleness-check line' \
  'agents/explorer.md' 'whose second is the staleness-check line'
assert_present 'explorer verifier criterion grades the staleness line and finding abstracts' \
  'agents/explorer.md' '^  criterion: ".*repos\[\]\.sha and dirty.*followed by the staleness-check line.*every abstract states a finding'
assert_present 'explore SKILL.md demotes the token to file-identity' \
  'skills/explore/SKILL.md' 'file-identity, \*\*not\*\* proof that preload fired'
assert_present 'explore SKILL.md requires the structured preload field' \
  'skills/explore/SKILL.md' 'preload: fired \| fallback'
assert_present 'explore SKILL.md gate treats a missing preload field as out-of-date' \
  'skills/explore/SKILL.md' 'A missing or unrecognized `preload:` field is an out-of-date agent definition'
assert_present 'explore dispatch contract forbids inferring fired from the token' \
  'skills/explore/reference/dispatch.md' 'does not infer `fired`'
assert_present 'explore evals grade matching-token-is-not-preload-proof' \
  'skills/explore/evals/evals.json' 'matching-token-is-file-identity-not-preload-proof'
assert_absent_in 'agents/intent-tracer.md does not embed the discipline-liveness token' \
  'agents/intent-tracer.md' 'discovery-trace-intent-preload-7b3e2d'
assert_present 'intent-tracer payload contract carries preload: fired|fallback' \
  'agents/intent-tracer.md' 'preload: fired'
assert_present 'intent-tracer early-emission checklist sets preload: beside the token' \
  'agents/intent-tracer.md' '`preload_token` echoed, `preload:` set'
assert_present 'trace-intent SKILL.md demotes the token to file-identity' \
  'skills/trace-intent/SKILL.md' 'file-identity, \*\*not\*\* proof that preload fired'
assert_present 'trace-intent SKILL.md requires the structured preload field' \
  'skills/trace-intent/SKILL.md' 'preload: fired \| fallback'
assert_present 'trace-intent dispatch contract forbids inferring fired from the token' \
  'skills/trace-intent/context/dispatch.md' 'do not infer `fired`'
assert_present 'trace-intent evals grade matching-token-is-not-preload-proof' \
  'skills/trace-intent/evals/evals.json' 'matching-token-is-file-identity-not-preload-proof'

assert_present 'gate row 7 passes a MEDIUM or LOW claim listed in the Gaps section' \
  'skills/research/SKILL.md' '^\| 7 \|.*listed in the Gaps section.*\| \*\*verifier\*\* \|'
assert_present 'gate row 12 is owned by the verifier' \
  'skills/research/SKILL.md' '^\| 12 \|.*jointly.*\| \*\*verifier\*\* \|'
assert_present 'gate row 12 routes a FAIL to Phase 2, else a Gap or Conflicts entry' \
  'skills/research/SKILL.md' '^\| 12 \|.*\| Phase 2\..*else a Gap or Conflicts entry \|$'
assert_present 'discipline 15 points at the joint-inference recipe' \
  'skills/research/SKILL.md' '^15\. \*\*.*"Joint-inference check"'
assert_present 'discipline-protocols.md carries the joint-inference section' \
  'skills/research/context/discipline-protocols.md' '^## Joint-inference check$'
assert_present 'the joint-inference check names the variable sub-test' \
  'skills/research/context/discipline-protocols.md' '\*\*Variable check\.\*\*'
assert_present 'the joint-inference check names the population sub-test' \
  'skills/research/context/discipline-protocols.md' '\*\*Population check\.\*\*'
assert_present 'the joint-inference check names the hedge-survival sub-test' \
  'skills/research/context/discipline-protocols.md' '\*\*Hedge-survival check\.\*\*'
assert_present 'counter-evidence already read is resolved in the artifact' \
  'skills/research/context/discipline-protocols.md' '^\*\*Counter-evidence already read'
assert_present 'a failing claim is a Gap or a Conflicts entry' \
  'skills/research/context/discipline-protocols.md' 'is a Gap or a Conflicts entry'
assert_present 'the sidecar header carries per-source measures' \
  'skills/research/context/artifact-shape.md' '^ +measures: '
assert_present 'the sidecar header carries per-claim inference' \
  'skills/research/context/artifact-shape.md' '^ +inference: '
assert_present 'the sidecar header carries per-claim qualifiers' \
  'skills/research/context/artifact-shape.md' '^ +qualifiers: '
assert_present 'an improvised header costs criteria 12 and 13 their evidence too' \
  'skills/research/SKILL.md' 'costs criteria 4, 6, 9, 12 and 13 their evidence'
assert_present 'the carry-forward line lists the new header fields' \
  'skills/research/SKILL.md' 'Carry this much into the read:.*measures.*inference.*qualifiers'
assert_present 'the fan-out obligation sends the synthesis to a verifier on every verifier-owned row' \
  'skills/research/context/dispatch.md' '^\*\*The synthesis .*fresh verifier for every verifier-owned row\*\* \(currently rows 4, 7, 12 and 14\)'
assert_present 'the synthesis verifier also checks claims the synthesis adds' \
  'skills/research/context/dispatch.md' 'a claim the synthesis adds'
assert_present 'the SKILL.md fan-out paragraph sends the synthesis to the verifier-owned rows' \
  'skills/research/SKILL.md' '^ +\*\*Fanning out over N topics.*fresh verifier for the verifier-owned rows'
assert_present 'the verifier is briefed on rows 4, 7, 12 and 14 by number' \
  'skills/research/context/dispatch.md' 'rows 4, 7, 12 and 14'
assert_present 'the verifier brief overrides the payload criterion string' \
  'skills/research/context/dispatch.md' 'verification_request\.criterion'
assert_present 'gotchas name criterion 12 among the verifier rows' \
  'skills/research/context/gotchas.md' 'Criteria 4, 7 and 12'
assert_present 'evals name criteria 12 and 14 among the verifier rows' \
  'skills/research/evals/evals.json' 'criteria 4, 7, 12 or 14'
assert_present 'evals grade a verbatim quote attached to a claim it does not support' \
  'skills/research/evals/evals.json' 'verbatim-quote-is-not-joint-inference'
status_words="$(grep -rnE -- 'CONFLICTED|UNSUPPORTED|CONFIRMED' "$PLUGIN_ROOT/skills/research" 2>/dev/null)"
if [[ -z "$status_words" ]]; then
  pass 'the research skill adds no status vocabulary for a failing claim'
else
  fail 'the research skill adds no status vocabulary for a failing claim'
  printf '%s\n' "$status_words" >&2
fi
assert_absent 'no stale two-row verifier count' \
  '([Cc]riteri(a|on)|rows) 4 (and|or) 7([^,0-9]|$)|[Tt]wo criteria are'
assert_present 'the gate states the Owner column governs over any other enumeration' \
  'skills/research/SKILL.md' 'Owner column governs over any enumeration'
assert_present 'researcher withholds four criteria' \
  'agents/researcher.md' 'Four criteria are'
assert_present 'researcher lists joint inference as a withheld criterion' \
  'agents/researcher.md' '^- the criterion requiring every accepted claim to follow jointly'
assert_present 'researcher verification request names joint-inference validity' \
  'agents/researcher.md' '^  criterion: ".*joint-inference validity'
assert_present 'the deep tier lists joint inference among the verifier rows' \
  'skills/research/context/deep-tier.md' 'verifier-owned rows \(independent corroboration, HIGH confidence, joint inference, the accepted-claim count\)'
assert_present 'the deep tier sends the synthesis to the verifier on every verifier-owned row' \
  'skills/research/context/deep-tier.md' 'synthesized root index also goes to a fresh verifier for every verifier-owned row, the accepted-claim count included'
assert_present 'row 12 has one pass bar: the primary measures the variable and population' \
  'skills/research/SKILL.md' "^\| 12 \|.*the claim's primary source measures the claim's variable and population"
assert_present 'a non-measuring corroborator is recorded, not counted' \
  'skills/research/context/discipline-protocols.md' 'recorded, not counted toward'
assert_absent 'no evals entry counts the gate criteria' \
  'all [0-9]+ binary criteria'

line_after() {
  awk -v pat="$2" 'found { print; exit } $0 ~ pat { found = 1 }' "$PLUGIN_ROOT/$1"
}

for agent in explorer researcher intent-tracer; do
  file="agents/$agent.md"
  limit="$(turns_of "$agent")"
  assert_present "$file states its limit as its own frontmatter maxTurns ($limit)" \
    "$file" "Your limit is \`maxTurns: ${limit}\`"
  stop="$(grep -m1 -oiE 'stop gathering by turn [0-9]+' "$PLUGIN_ROOT/$file" | tr -dc '0-9')"
  if [[ -n "$stop" && -n "$limit" && "$stop" -gt 0 && "$stop" -lt "$limit" ]]; then
    pass "$file names a stop-gathering turn ($stop) below its limit ($limit)"
  else
    fail "$file names a stop-gathering turn (${stop:-unset}) below its limit (${limit:-unset})"
  fi
  default="$(grep -m1 -oE 'absent, use turn [0-9]+' "$PLUGIN_ROOT/$file" | tr -dc '0-9')"
  if [[ -n "$stop" && "$stop" == "$default" ]]; then
    pass "$file stop turn ($stop) equals its Budget-bullet default ($default)"
  else
    fail "$file stop turn (${stop:-unset}) equals its Budget-bullet default (${default:-unset})"
  fi
  assert_present "$file ignores a Turn budget above its default and notes it" \
    "$file" 'A value above that default is ignored and noted in'
  assert_present "$file writes the index skeleton marked in progress" \
    "$file" 'Run status: in progress'
  assert_present "$file places the marker in the slot after the title heading" \
    "$file" 'first non-blank line after the level-1 title heading'
  assert_present "$file says the gate reads only that slot" \
    "$file" 'gate reads only that slot'
  assert_present "$file replaces the marker in its final write" \
    "$file" 'Run status: complete'
  assert_present "$file reads the envelope's Turn budget line" \
    "$file" 'Turn budget:'
  assert_present "$file keeps a denied path unread by every other tool" \
    "$file" 'is not reached through `Bash`, a script, `Grep`, or any other tool'
done
assert_present "research-verifier states its limit as its own frontmatter maxTurns ($verifier_turns)" \
  'agents/research-verifier.md' "Your limit is \`maxTurns: ${verifier_turns}\`"
verifier_stop="$(grep -m1 -oiE 'stop gathering by turn [0-9]+' "$PLUGIN_ROOT/agents/research-verifier.md" | tr -dc '0-9')"
if [[ -n "$verifier_stop" && -n "$verifier_turns" && "$verifier_stop" -gt 0 && "$verifier_stop" -lt "$verifier_turns" ]]; then
  pass "research-verifier names a stop-gathering turn ($verifier_stop) below its limit ($verifier_turns)"
else
  fail "research-verifier names a stop-gathering turn (${verifier_stop:-unset}) below its limit (${verifier_turns:-unset})"
fi
assert_absent 'no agent says it cannot observe its own turn budget' \
  'cannot observe your own remaining turn'

if [[ "$(line_after reference/parent-contract.md '^Budget: ')" == 'Turn budget: '* ]]; then
  pass 'the parent-contract envelope carries Turn budget: directly under Budget:'
else
  fail 'the parent-contract envelope carries Turn budget: directly under Budget:'
fi
if [[ "$(line_after skills/research/context/deep-tier.md '^ +Budget: ')" =~ ^\ +Turn\ budget:\  ]]; then
  pass 'the deep-tier envelope carries Turn budget: directly under Budget:'
else
  fail 'the deep-tier envelope carries Turn budget: directly under Budget:'
fi

assert_present 'discipline.md names the read-only gh search forms' \
  'skills/research/context/discipline.md' 'gh search issues'
assert_present 'discipline.md says why the -X and -f forms prompt' \
  'skills/research/context/discipline.md' 'Bash\(gh api -X \*\)'
assert_present 'researcher points at the read-only gh guidance' \
  'agents/researcher.md' 'read-only `gh`'

assert_present 'the sources[] schema carries role: primary' \
  'skills/research/context/artifact-shape.md' '^ +role: primary +# primary \| corroborator'
assert_present 'artifact-shape requires exactly one primary per accepted claim' \
  'skills/research/context/artifact-shape.md' 'exactly one `primary`'
assert_present 'the joint-inference check ties the primary to role: primary' \
  'skills/research/context/discipline-protocols.md' '`role: primary`'

assert_absent 'no file says the sub-agents page has no partial-return semantics' \
  'partial-return semantics'
for file in skills/explore/reference/dispatch.md skills/research/context/dispatch.md \
  reference/parent-contract-verification.md; do
  assert_present "$file quotes the current partial-marking behavior" \
    "$file" 'returns its output marked as partial'
done
for file in skills/explore/reference/dispatch.md skills/research/context/dispatch.md \
  skills/trace-intent/context/dispatch.md skills/research/context/gotchas.md; do
  assert_present "$file points at the turn-limit harness-facts record" \
    "$file" 'A turn-limit stop returns partial output, and the parent can resume the agent'
  assert_absent_in "$file carries no copy of the turn-limit basis" \
    "$file" 'The partial marking requires'
done
assert_present 'parent-contract-verification holds the turn-limit harness-facts record' \
  'reference/parent-contract-verification.md' '^### A turn-limit stop returns partial output, and the parent can resume the agent$'
assert_present 'the research gotchas describe resume by SendMessage' \
  'skills/research/context/gotchas.md' '`SendMessage` addressed by'

assert_absent 'no file says a half-written artifact set cannot be told apart without the marker' \
  'half-written artifact set cannot be told apart'
for file in reference/parent-contract-verification.md skills/explore/reference/dispatch.md \
  skills/research/context/dispatch.md; do
  assert_present "$file names the in-progress marker where it discusses a partial slice" \
    "$file" 'Run status: in progress'
done
for file in skills/explore/reference/dispatch.md skills/research/context/dispatch.md \
  skills/trace-intent/context/dispatch.md; do
  assert_present "$file places the marker in the slot after the title heading" \
    "$file" 'first non-blank line after the level-1 title heading'
  assert_present "$file says the gate reads only that slot" \
    "$file" 'gate reads only that slot'
done
assert_absent 'no markdown puts a space inside a heading-marker code span (MD038)' \
  '`# `'
assert_absent 'no file says the gate reads the first Run status: line' \
  'first `Run status:` line'
for file in reference/parent-contract.md skills/research/context/deep-tier.md; do
  assert_present "$file bounds the Turn budget placeholder by the default stop turn" \
    "$file" "Turn budget: <.*at or below the agent's default stop turn \(30\)"
done
for file in skills/explore/reference/dispatch.md skills/research/context/dispatch.md \
  skills/trace-intent/context/dispatch.md; do
  assert_present "$file refuses a by-value body still marked in progress" \
    "$file" '`Run status: complete` or no marker; one'
done
assert_absent 'no file narrates the 40-turn incidents as the Turn budget rationale' \
  'bounded nothing: dispatched runs stopped'

for field in published applies_to standing; do
  assert_present "the sources[] schema carries $field" \
    'skills/research/context/artifact-shape.md' "^ {8}${field}: "
done
assert_present 'the sources[] schema carries dated_by' \
  'skills/research/context/artifact-shape.md' '^ {8}dated_by: '
assert_present 'artifact-shape has the undated-living-doc dating subsection' \
  'skills/research/context/artifact-shape.md' '^### Dating an undated living doc$'
assert_present 'artifact-shape says a serve-time header is not a publication date' \
  'skills/research/context/artifact-shape.md' 'records when the page was served, so it is never a publication date'
for family in 'code\.claude\.com `/docs/en/` pages' 'Microsoft Learn'; do
  assert_present "the dating table has a $family row with an as-of date" \
    'skills/research/context/artifact-shape.md' "^\\| ${family} \\|.*\\| 20[0-9]{2}-[0-9]{2}-[0-9]{2} \\|"
done
assert_present 'the verifier grades the recorded dating method' \
  'agents/research-verifier.md' 'Grade the recorded dating method, never pick your own'
assert_present 'the dispatch brief tells the verifier to grade the dating method' \
  'skills/research/context/dispatch.md' 'Brief it on the dating method'
assert_present 'each claim carries its target applies_to' \
  'skills/research/context/artifact-shape.md' '^ {4}applies_to: '
assert_present 'the index records evidence_use' \
  'skills/research/context/artifact-shape.md' 'evidence_use: internal \| publish'
assert_present 'gate row 13 is run-owned with a script verdict' \
  'skills/research/SKILL.md' '^\| 13 \|.*check-source-applicability\.py.*\| run, \*\*script verdict\*\* \|'
assert_present 'row 13 applies to inline runs too' \
  'skills/research/SKILL.md' '^\| 13 \|.*inline included'
assert_present 'row 4 counts only current corroborators' \
  'skills/research/SKILL.md' '^\| 4 \|.*`current` corroborators'
assert_present 'row 12 runs era and scenario checks on every cited source' \
  'skills/research/SKILL.md' '^\| 12 \|.*every cited source passes the variable, population, era and scenario checks'
assert_present 'the joint-inference check names the era sub-test' \
  'skills/research/context/discipline-protocols.md' '\*\*Era check\.\*\*'
assert_present 'the joint-inference check names the scenario sub-test' \
  'skills/research/context/discipline-protocols.md' '\*\*Scenario check\.\*\*'
assert_present 'the checks run on every cited source' \
  'skills/research/context/discipline-protocols.md' 'checks on \*\*every cited source\*\*'
assert_present 'discipline-protocols.md states the publish tightening' \
  'skills/research/context/discipline-protocols.md' '^\*\*Evidence the user will publish\.\*\*'
assert_present 'the recency gate says it dates claims, not sources' \
  'skills/research/context/discipline.md' 'This gate dates claims, not sources'
assert_present 'the parent contract ships an Evidence use line' \
  'reference/parent-contract.md' '^Evidence use: <internal\|publish>$'
assert_present 'the parent contract ships a Research config line' \
  'reference/parent-contract.md' '^Research config: corroborators=<n> recency=<active>/<standard>/<guide>$'
assert_present 'the researcher input contract names the Research config line' \
  'agents/researcher.md' '^- \*\*Research config\*\*: `corroborators=<n> recency='
assert_present 'the parent contract counts three research-only lines' \
  'reference/parent-contract.md' 'Research adds three more labeled lines'
assert_absent 'no file says research adds only one envelope line' \
  'Research adds one more labeled line'
assert_present 'the research parent-obligation table carries an Evidence use row' \
  'skills/research/context/dispatch.md' '^\| Evidence use \|'
assert_present 'the deep tier dispatches with an Evidence use line' \
  'skills/research/context/deep-tier.md' '^ +Evidence use: '
assert_present 'the verifier is briefed on applicability' \
  'skills/research/context/dispatch.md' '^ +\*\*Brief it on applicability too\.\*\*'
assert_present 'the researcher copies evidence use into the index' \
  'agents/researcher.md' 'as `evidence_use:` in your first write'
assert_present 'the researcher payload mirrors the applicability verdict' \
  'agents/researcher.md' '^applicability: pass +# pass \| fail'
for file in skills/research/SKILL.md reference/parent-contract-verification.md \
  skills/research/context/dispatch.md skills/research/context/deep-tier.md agents/researcher.md; do
  assert_present "$file names the source-applicability checker" \
    "$file" 'check-source-applicability\.py|source-applicability'
done
step5="$(sed -n '/^5\. \*\*Write the artifact/,/^6\. /p' \
  "$PLUGIN_ROOT/skills/research/context/deep-tier.md" | tr '\n' ' ' | tr -s ' ')"
for field in "claim's \`applies_to:\`" '`role`' '`published`' '`applies_to`' '`standing:`'; do
  if [[ "$step5" == *"$field"* ]]; then
    pass "deep-tier step 5 writes the gated header field $field"
  else
    fail "deep-tier step 5 writes the gated header field $field"
  fi
done
assert_present 'the parent passes its envelope mode to the checker' \
  'skills/research/SKILL.md' '--expect-evidence-use'
if [[ -f "$PLUGIN_ROOT/scripts/check-source-applicability.py" ]]; then
  pass 'the source-applicability checker ships'
else
  fail 'the source-applicability checker ships'
fi

flat() { sed 's/^> //' "$PLUGIN_ROOT/$1" | tr '\n' ' ' | tr -s ' '; }
cred_heading='^## Credentials stay unread, stated once$'
assert_present 'the parent contract owns the credential read boundary' \
  'reference/parent-contract.md' "$cred_heading"
cred_owners="$(surface | xargs grep -lE -- "$cred_heading" 2>/dev/null | wc -l | tr -d ' ')"
if [[ "$cred_owners" -eq 1 ]]; then
  pass 'the credential read boundary has exactly one owner'
else
  fail "the credential read boundary has exactly one owner — $cred_owners files carry the heading"
fi
assert_present 'the credential boundary names git credential fill' \
  'reference/parent-contract.md' '`git credential fill`'
assert_present 'the credential boundary names the operator deny rules' \
  'reference/parent-contract.md' '`Bash\(git credential \*\)`'
for agent in explorer researcher intent-tracer; do
  assert_present "agents/$agent.md points at the credential read boundary" \
    "agents/$agent.md" '"Credentials stay unread, stated once"'
  assert_absent_in "agents/$agent.md does not restate the credential command list" \
    "agents/$agent.md" 'gh auth token'
done

cred_section="$(sed -n '/^## Credentials stay unread, stated once$/,/^## Read each file once/p' \
  "$PLUGIN_ROOT/reference/parent-contract.md" | tr '\n' ' ' | tr -s ' ')"
for scope in 'per-gap workers' 'sibling verifier'; do
  if [[ "$cred_section" == *"$scope"* ]]; then
    pass "the credential section names the $scope"
  else
    fail "the credential section names the $scope"
  fi
done
if [[ "$cred_section" == *allowUnsandboxedCommands* ]]; then
  fail 'the credential section does not restate the sandbox settings'
else
  pass 'the credential section does not restate the sandbox settings'
fi
cred_pointer='verify presence only, never read or print a value; rule and forbidden commands: .*parent-contract\.md, Credentials stay unread'
if [[ "$(flat skills/research/context/discipline.md)" =~ Credentials:\ $cred_pointer ]]; then
  pass "discipline.md's per-gap worker brief carries the credential pointer"
else
  fail "discipline.md's per-gap worker brief carries the credential pointer"
fi
assert_present 'the sibling verifier Posture line carries the credential pointer' \
  'reference/parent-contract-verification.md' "^Posture: .*credentials: $cred_pointer"
if [[ "$(flat agents/research-verifier.md)" == *'credential file is not to be `Read` either'* ]]; then
  pass 'agents/research-verifier.md bars a credential file from Read'
else
  fail 'agents/research-verifier.md bars a credential file from Read'
fi

readonce_heading='^## Read each file once, stated once$'
readonce_phrases=(
  'A file you have already read in this run is still in your context'
  'spends two turns on one read'
  'so your reads stay easy to recognize as reads'
)
readonce_owners="$(grep -cE -- "$readonce_heading" "$PLUGIN_ROOT/reference/parent-contract.md")"
if [[ "$readonce_owners" -eq 1 ]]; then
  pass 'the parent contract carries the read-once heading exactly once'
else
  fail "the parent contract carries the read-once heading exactly once — found $readonce_owners"
fi
readonce_stray="$(surface | grep -v '/reference/parent-contract\.md$' | xargs grep -lE -- "$readonce_heading" 2>/dev/null | wc -l | tr -d ' ')"
if [[ "$readonce_stray" -eq 0 ]]; then
  pass 'no other file carries the read-once heading'
else
  fail "no other file carries the read-once heading — $readonce_stray other file(s) do"
fi
contract_flat="$(flat reference/parent-contract.md)"
for phrase in "${readonce_phrases[@]}"; do
  if [[ "$contract_flat" == *"$phrase"* ]]; then
    pass "the parent contract states the read-once rule: $phrase"
  else
    fail "the parent contract states the read-once rule — no match for: $phrase"
  fi
done
for agent in explorer researcher intent-tracer research-verifier; do
  assert_present "agents/$agent.md points at the read-once rule" \
    "agents/$agent.md" '"Read each file once, stated once"'
  agent_flat="$(flat "agents/$agent.md")"
  copied=0
  for phrase in "${readonce_phrases[@]}"; do
    [[ "$agent_flat" == *"$phrase"* ]] && copied=1
  done
  if [[ "$copied" -eq 0 ]]; then
    pass "agents/$agent.md does not restate the read-once rule"
  else
    fail "agents/$agent.md does not restate the read-once rule"
  fi
done

assert_present 'researcher states that whoever dispatched it owes the acceptance gate' \
  'agents/researcher.md' '^## Whoever dispatched you owes the acceptance gate$'
assert_present 'the researcher payload names the gate it is owed' \
  'agents/researcher.md' '^gate_owed: "the full post-dispatch acceptance gate, not only check-dispatch-artifact\.sh, check-coverage-complete\.sh and check-source-applicability\.py: it also owes the discovery:research-verifier dispatch and project fit\. Source: the discovery plugin.s skills/research/SKILL\.md .Post-dispatch acceptance gate. and reference/parent-contract-verification\.md .Running the acceptance gate."$'
assert_present 'the parent contract says a direct dispatch owes the gate' \
  'reference/parent-contract-verification.md' 'including a direct dispatch of$'
assert_present 'the research skill still carries the gate the pointer names' \
  'skills/research/SKILL.md' '^\*\*Post-dispatch acceptance gate\. '

verifier='agents/research-verifier.md'
if [[ -f "$PLUGIN_ROOT/$verifier" ]]; then
  pass 'the research verifier agent ships'
  assert_present 'the verifier names an explicit model' "$verifier" '^model: [a-z]'
  assert_present 'the verifier allowlist holds only read tools' \
    "$verifier" '^tools: "Read, Grep, Glob, WebFetch, WebSearch"$'
  assert_present 'the verifier returns the literal verification line' \
    "$verifier" '^verification_line: "verification: pass \(research-verifier, <YYYY-MM-DD>\)"$'
else
  fail 'the research verifier agent ships'
fi
assert_present 'SKILL.md carries a copyable verifier dispatch block' \
  'skills/research/SKILL.md' '^  subagent_type: "discovery:research-verifier",$'
assert_present 'SKILL.md dispatches the verifier at the gate-printed index path' \
  'skills/research/SKILL.md' 'Target: <the index= path the artifact gate printed>'
for file in skills/research/SKILL.md skills/research/context/dispatch.md \
  skills/research/context/artifact-shape.md; do
  assert_present "$file records a cost skip as skipped (cost)" "$file" 'verification: skipped \(cost\)|`skipped \(cost\)`'
done
assert_present 'the researcher writes verification: pending in its first write' \
  'agents/researcher.md' 'first write carries `verification: pending`'
if [[ "$(flat agents/explorer.md)" == *'From your first write, the same frontmatter carries `verification: pending`'* ]]; then
  pass 'the explorer writes verification: pending in its first write'
else
  fail 'the explorer writes verification: pending in its first write'
fi
if [[ "$(flat agents/intent-tracer.md)" == *"The skeleton's frontmatter carries \`verification: pending\`"* ]]; then
  pass 'the intent-tracer writes verification: pending in its skeleton'
else
  fail 'the intent-tracer writes verification: pending in its skeleton'
fi
assert_present 'the artifact gate prints the verification value' \
  'scripts/check-dispatch-artifact.sh' "printf 'verification=%s"

verifier_heading='^## The sibling verifier, stated once$'
verifier_line='^verification: <pass\|fail\|unverified> \(<worker>, <YYYY-MM-DD>\)$'
assert_present 'the parent contract owns the sibling verifier' \
  'reference/parent-contract-verification.md' "$verifier_heading"
assert_present 'the parent contract states the literal write-back line' \
  'reference/parent-contract-verification.md' "$verifier_line"
assert_present 'the parent contract names the verifier route' \
  'reference/parent-contract-verification.md' '^\*\*Route\.\*\* `explore` and `trace-intent` dispatch a `general-purpose` subagent'
assert_present 'the parent contract states the no-verifier fallback' \
  'reference/parent-contract-verification.md' '`verification: unverified \(none, <YYYY-MM-DD>\)`'
for pair in "heading:$verifier_heading" "write-back line:$verifier_line"; do
  owners="$(surface | xargs grep -lE -- "${pair#*:}" 2>/dev/null | wc -l | tr -d ' ')"
  if [[ "$owners" -eq 1 ]]; then
    pass "the sibling verifier's ${pair%%:*} is stated exactly once"
  else
    fail "the sibling verifier's ${pair%%:*} is stated exactly once — $owners files carry it"
  fi
done
for file in skills/explore/SKILL.md skills/research/context/dispatch.md \
  skills/trace-intent/context/dispatch.md; do
  assert_present "$file points at the sibling verifier" \
    "$file" '"The sibling verifier, stated once"'
done

values_heading='^### The `verification:` values$'
assert_present 'the parent contract owns the verification: values table' \
  'reference/parent-contract-verification.md' "$values_heading"
values_owners="$(surface | xargs grep -lE -- "$values_heading" 2>/dev/null | wc -l | tr -d ' ')"
values_count="$(grep -cE -- "$values_heading" "$PLUGIN_ROOT/reference/parent-contract-verification.md")"
if [[ "$values_owners" -eq 1 && "$values_count" -eq 1 ]]; then
  pass 'the verification: values heading exists exactly once'
else
  fail "the verification: values heading exists exactly once — $values_owners files carry it, $values_count times in the parent contract"
fi
values_table="$(awk '/^### The `verification:` values$/ {on=1; next} on && /^#/ {exit} on' \
  "$PLUGIN_ROOT/reference/parent-contract-verification.md")"
for value in 'pass (research-verifier, <date>)' \
  'fail rows <n>[,<n>…] (research-verifier, <date>)' \
  'skipped (cost)' 'unverified (none, <date>)' 'pending'; do
  if [[ "$values_table" == *"| \`$value\` |"* ]]; then
    pass "the values table has a row for $value"
  else
    fail "the values table has a row for $value"
  fi
  if grep -qF -- "\`$value\`" "$PLUGIN_ROOT/skills/research/context/artifact-shape.md"; then
    pass "artifact-shape.md lists $value as the table does"
  else
    fail "artifact-shape.md lists $value as the table does"
  fi
done

assert_absent 'no file has a verifier return pass or fail on a verdict: line' \
  'verdict: (pass|fail)'
assert_present 'the explore and trace-intent verifier returns result: pass or result: fail' \
  'reference/parent-contract-verification.md' '^Return: first line `result: pass` or `result: fail`'

intro_flat="$(sed '/^## The pre-dispatch envelope$/q' "$PLUGIN_ROOT/reference/parent-contract.md" | tr '\n' ' ')"
if grep -qiE '(^|[^[:alpha:]])(one|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve|[0-9]+) statements' <<<"$intro_flat"; then
  fail 'the parent contract intro spells out no count before statements'
else
  pass 'the parent contract intro spells out no count before statements'
fi

assert_present 'blindspot names the explore workflow spoke' \
  'skills/blindspot/SKILL.md' 'skills/explore/reference/workflow\.md'
assert_absent_in 'blindspot does not send the moved dimensions to the explore hub' \
  'skills/blindspot/SKILL.md' 'skills/explore/SKILL\.md'
assert_present 'the researcher names the phases spoke' \
  'agents/researcher.md' 'skills/research/context/phases\.md'
for file in skills/research/SKILL.md skills/blindspot/SKILL.md; do
  assert_present "$file carries a Next section" "$file" '^## Next$'
done

for agent in explorer researcher intent-tracer research-verifier; do
  file="agents/$agent.md"
  if grep -qE "^skills:.*report|^[[:space:]]+-[[:space:]]*[\"']?(discovery:)?report[\"']?[[:space:]]*$" \
    < <(awk 'NR == 1 && $0 == "---" { on = 1; next } on && $0 == "---" { exit } on' "$PLUGIN_ROOT/$file"); then
    fail "$file does not preload the report return contract"
  else
    pass "$file does not preload the report return contract"
  fi
  sections="$(grep -cE '^## Return exactly this' "$PLUGIN_ROOT/$file")"
  if [[ "$sections" -eq 1 ]]; then
    pass "$file has exactly one Return exactly this section"
  else
    fail "$file has exactly one Return exactly this section — found $sections"
  fi
done

single_heading='## Single-source first-party content claims'
assert_present 'gate row 4 has a single source branch that states why only one publisher exists' \
  'skills/research/SKILL.md' '^\| 4 \|.*flagged `single source`.*why only one publisher exists'
assert_present 'gate row 4 says a repost is not a second source' \
  'skills/research/SKILL.md' '^\| 4 \|.*a repost is not a second source'
assert_present 'gate row 4 keeps behavior claims at two corroborators' \
  'skills/research/SKILL.md' '^\| 4 \|.*a behavior claim'
assert_present 'gate row 7 accepts HIGH (single source)' \
  'skills/research/SKILL.md' '^\| 7 \|.*`HIGH \(single source\)`'
assert_present 'discipline 5 points at the single-source exception' \
  'skills/research/SKILL.md' "^5\. .*\"Single-source first-party content claims\""
assert_present 'discipline.md carries the single-source section' \
  'skills/research/context/discipline.md' "^$single_heading$"
assert_absent 'no file scopes first-party content claims to one publisher' \
  'what a named Anthropic (page|file)'
assert_present 'a content claim carries no subject_pool and escapes the cap' \
  'skills/research/context/discipline.md' '^\*\*A content claim is not a single-publisher fact\.\*\*.*carries no `subject_pool` and the cap'
assert_present 'the single-publisher definition excludes flagged content claims' \
  'skills/research/context/discipline-protocols.md' '^A claim is single-publisher when.*never fits this definition.*`single_source:` or `subject_pool:`, never both'
assert_present 'the verifier exempts a flagged content claim from the cap' \
  'agents/research-verifier.md' 'single-publisher cap does not apply to it'
assert_present 'discipline-protocols.md defines the HIGH (single source) level' \
  'skills/research/context/discipline-protocols.md' '^- \*\*HIGH \(single source\)\*\*'
assert_present 'discipline.md lets a flagged claim ground a code edit with the flag carried' \
  'skills/research/context/discipline.md' 'may ground a code edit'
assert_present 'an authoritative paper'"'"'s reported result can carry the flag' \
  'skills/research/context/discipline.md' '^\*\*A paper'"'"'s reported result can be a content claim\.\*\*.*authoritative on its topic'
assert_present 'discipline.md keeps behavior claims at two corroborators' \
  'skills/research/context/discipline.md' '^\*\*A behavior claim is not a content claim\.\*\*'
assert_present 'the corroboration rule points at the exception' \
  'skills/research/context/discipline-protocols.md' '^\*\*Authoritative is not a waiver for corroboration\.\*\*.*Single-source first-party content claims'
assert_present 'the sidecar header carries the single_source reason' \
  'skills/research/context/artifact-shape.md' '^ {4}single_source: '
assert_present 'the sidecar confidence vocabulary lists HIGH (single source)' \
  'skills/research/context/artifact-shape.md' 'confidence: HIGH +# HIGH \| HIGH \(single source\) \| MEDIUM \| LOW'
assert_present 'the verifier grades the stated single_source reason' \
  'agents/research-verifier.md' '`single_source:` reason'
assert_present 'the researcher records the reason in the header' \
  'agents/researcher.md' '`single_source:`'
assert_present 'a research pass keeps the single source flag' \
  'reference/parent-contract-verification.md' '^\| `pass \(research-verifier, <date>\)` \|.*`single source` flag'
assert_present 'gotchas name the repost trap' \
  'skills/research/context/gotchas.md' '^- \*\*Counting a repost as the second source\.\*\*'
assert_present 'the deep tier keeps the flag through the synthesis' \
  'skills/research/context/deep-tier.md' 'keeps its `single source` flag'
for name in single-source-content-claim-passes-flagged non-anthropic-first-party-content-claim-passes-flagged behavior-claim-from-one-page-is-a-gap authoritative-paper-reports-claim-passes-flagged non-authoritative-paper-reports-claim-is-a-gap; do
  assert_present "research evals grade $name" 'skills/research/evals/evals.json' "\"name\": \"$name\""
done
single_owners="$(surface | xargs grep -lE -- "^$single_heading$" 2>/dev/null | wc -l | tr -d ' ')"
if [[ "$single_owners" -eq 1 ]]; then
  pass 'the single-source definition has exactly one owner'
else
  fail "the single-source definition has exactly one owner — $single_owners files carry the heading"
fi
recbasis="$PLUGIN_ROOT/../../docs/contracts/recommendation-basis/README.md"
[[ -f "$recbasis" ]] || recbasis="$PLUGIN_ROOT/../../docs/conventions/recommendation-basis/README.md"
if [[ ! -f "$recbasis" ]]; then
  pass 'recommendation-basis carry-forward not checked outside the monorepo'
elif grep -qE 'Basis: verified \(single source\)' "$recbasis"; then
  pass 'recommendation-basis carries the single source flag into the Basis label'
else
  fail 'recommendation-basis carries the single source flag into the Basis label'
fi

assert_present 'discipline 5 names criterion 7 beside the floor' \
  'skills/research/SKILL.md' '^5\. \*\*Source-tier ratio per claim\*\*.*criterion 7'
assert_present 'the Gaps line names claims below criterion 7' \
  'skills/research/SKILL.md' '^5\. \*\*Gaps\*\*.*criterion 7'
assert_present 'gate row 4 points at the single-publisher rule' \
  'skills/research/SKILL.md' '^\| 4 \|.*"Single-publisher facts"'
assert_present 'the source-tier ratio section names criterion 7' \
  'skills/research/context/discipline.md' '^Every accepted claim has at least one Tier 0/1 source.*criterion 7'
assert_present 'authoritative-is-not-a-waiver points at the single-publisher rule' \
  'skills/research/context/discipline-protocols.md' '^\*\*Authoritative is not a waiver for corroboration\.\*\*.*"Single-publisher facts"'
assert_present 'discipline-protocols.md carries the single-publisher section' \
  'skills/research/context/discipline-protocols.md' '^## Single-publisher facts$'
assert_present 'the Phase 1 gap list names criterion 7' \
  'skills/research/context/phases.md' '^- \*\*Gaps\*\* \(numbered\)\..*criterion 7'
assert_present 'each claim can carry subject_pool' \
  'skills/research/context/artifact-shape.md' '^ {4}subject_pool: '
assert_present 'the researcher names criterion 7 beside the corroborator floor' \
  'agents/researcher.md' '^- the criterion requiring ≥2 \*\*independent\*\* corroborators per accepted claim.*criterion 7'
assert_present 'the researcher verification request names single-publisher labeling' \
  'agents/researcher.md' '^  criterion: ".*single-publisher'
for field in pool subject_pool; do
  assert_present "the research verifier grades \`$field\`" \
    'agents/research-verifier.md' "\`$field\`"
done
assert_present 'evals grade a single-publisher claim that is not accepted' \
  'skills/research/evals/evals.json' 'single-publisher-claim-is-labeled-not-accepted'

assert_present 'how to invoke runs each gate as one plain command per Bash call' \
  'reference/parent-contract-verification.md' 'one plain command, one Bash call per gate'
assert_present 'how to invoke gives the worktree-isolation reason' \
  'reference/parent-contract-verification.md' 'worktree-isolated session'
assert_present 'the deep-tier fan-out says a sub-slice is not named git' \
  'skills/research/context/deep-tier.md' 'Do not name a sub-slice `git`'

assert_present 'gate row 4 is quantified over accepted claims' \
  'skills/research/SKILL.md' '^\| 4 \| Every accepted claim has ≥`research_corroborators` \(default 2\) INDEPENDENT'
assert_absent 'no gate row 4 quantified over every claim' \
  '^\| 4 \| Every claim has'
assert_present 'gate row 14 grades the accepted count and the inconclusive line, owned by the verifier' \
  'skills/research/SKILL.md' '^\| 14 \|.*`accepted:`.*`Inconclusive: no claim accepted\.`.*A zero with that line passes.*\| \*\*verifier\*\* \|'
assert_present 'the verifier dispatch block names row 14' \
  'skills/research/SKILL.md' '^ +Rows: 4, 7, 12, 14$'
assert_present 'the Summary opens with the inconclusive line at zero accepted' \
  'skills/research/SKILL.md' '^1\. \*\*Summary\*\*.*`Inconclusive: no claim accepted\.`'
assert_present 'the index frontmatter carries accepted:' \
  'skills/research/context/artifact-shape.md' '^\*\*`accepted:` is the number of accepted claims\*\*'
assert_present 'the verifier names row 14 among its rows' \
  'agents/research-verifier.md' 'currently 4, 7, 12 and 14'
assert_present 'the verifier return block carries row 14' \
  'agents/research-verifier.md' '^  "14": pass'
assert_present 'the verifier grades a zero-accepted artifact under row 14' \
  'agents/research-verifier.md' 'Rows 4, 7 and 12 hold vacuously when no claim is accepted'
assert_present 'the researcher sets accepted: in its final write' \
  'agents/researcher.md' 'sets the frontmatter.s `accepted:` count'
assert_present 'the parent contract names row 14 among the verifier rows' \
  'reference/parent-contract-verification.md' 'rows 4, 7, 12 and 14'
assert_absent 'no stale three-row verifier count' \
  'on (rows|criteria) 4, 7 and 12[ .]|currently (rows )?4, 7 and 12|outcome-gate rows 4, 7 and 12|criteria 4, 7 or 12;|Three criteria are|Rows: 4, 7, 12"'
assert_present 'evals cover an artifact whose every claim is a Gap' \
  'skills/research/evals/evals.json' '"name": "every-claim-a-gap-is-stated-inconclusive"'
assert_present 'evals cover a count that includes a Gap claim' \
  'skills/research/evals/evals.json' '"name": "accepted-count-excludes-gap-claims"'

assert_present 'gate row 14 excludes Gap claims and unresolved Conflicts claims from the count' \
  'skills/research/SKILL.md' '^\| 14 \| The index.s `accepted:` counts the claims neither in Gaps nor unresolved in Conflicts;'
assert_present 'artifact-shape counts a Conflicts claim only when the entry resolves in its favor' \
  'skills/research/context/artifact-shape.md' 'A claim recorded under Conflicts counts only when its entry resolves in the claim.s favor'
assert_present 'the verifier excludes unresolved Conflicts claims from the count it compares' \
  'agents/research-verifier.md' 'nor left unresolved in Conflicts'
assert_present 'the researcher counts neither Gap nor unresolved Conflicts claims' \
  'agents/researcher.md' 'claims in neither Gaps nor an unresolved Conflicts entry'
assert_absent 'no accepted count defined by the Gaps section alone' \
  'counts the claims not listed under Gaps|evidence table presents that the Gaps section does not list'
assert_present 'evals cover an artifact whose every claim is rejected under Conflicts' \
  'skills/research/evals/evals.json' '"name": "every-claim-in-conflicts-is-stated-inconclusive"'
assert_present 'the synthesis verifier counts the root index under row 14' \
  'skills/research/context/dispatch.md' 'Row 14 counts the synthesized index.s own accepted claims'
assert_present 'the verifier reads the sub-slice indexes a synthesized root names' \
  'agents/research-verifier.md' 'A synthesized slice-root index is the one exception'
assert_present 'research evals send the synthesized deep-tier root to rows 4, 7, 12 and 14' \
  'skills/research/evals/evals.json' 'synthesized slice-root RESEARCH.md goes to a fresh verifier on rows 4, 7, 12 and 14'
assert_absent 'no synthesis verifier briefed on criterion 12 alone' \
  'verifier for criterion 12'

assert_present 'the verifier contract documents an optional Snapshots: field' \
  'agents/research-verifier.md' '^- \*\*Snapshots\*\* \(optional\): `<url> -> <path>` lines'
assert_present 'the verifier Reads a listed snapshot in place of re-fetching the page' \
  'agents/research-verifier.md' 'For a listed URL, Read the snapshot'
assert_present 'the verifier return block records which URLs it graded from a snapshot' \
  'agents/research-verifier.md' '^graded_from_snapshot: \[\]'
assert_present 'the verifier reports a truncated primary instead of grading it absent' \
  'agents/research-verifier.md' '`truncated primary: <url>` in `problems:`'
assert_present 'the verifier points at the live WebFetch tool behavior section' \
  'agents/research-verifier.md' 'tools-reference#webfetch-tool-behavior'
assert_present 'the dispatch brief saves a truncated primary with the discipline fetch recipe' \
  'skills/research/context/dispatch.md' 'recipe under "A size failure is the same trigger"'
assert_present 'the dispatch brief creates the snapshot directory before the fetch recipe runs' \
  'skills/research/context/dispatch.md' 'makes only the final path component'
assert_present 'the dispatch brief points at the upstream-drift rung for the raw-markdown channel' \
  'skills/research/context/dispatch.md' 'upstream-drift/README.md#the-rungs'
assert_present 'the dispatch brief re-dispatches the verifier with a Snapshots: line' \
  'skills/research/context/dispatch.md' '^   Snapshots: <url> -> <absolute path of the saved copy>$'
assert_present 'the dispatch brief keeps snapshots where the verifier Read reaches them' \
  'skills/research/context/dispatch.md' 'permissions#working-directories'

assert_present 'artifact-shape states the cite-not-restate rule' \
  'skills/research/context/artifact-shape.md' '^\*\*Restatements cite; they do not restate\.\*\* The verbatim rule for abstracts extends'
assert_present 'artifact-shape gives each claim an id: after claim:' \
  'skills/research/context/artifact-shape.md' '^ {4}id: M1 +# the claim ID every restatement cites'
assert_present 'artifact-shape names the restatement checker' \
  'skills/research/context/artifact-shape.md' 'scripts/check-restatement-labels\.py'
assert_present 'dispatch.md runs the restatement check and reads its exit status' \
  'skills/research/context/dispatch.md' '^"<plugin-root>/scripts/check-restatement-labels\.py" <that index.s directory>$'
assert_present 'the researcher cites claim IDs in restatements' \
  'agents/researcher.md' '^\*\*Restatements cite; they do not restate\.\*\*'
assert_present 'the verifier grades restatements under row 12' \
  'agents/research-verifier.md' '^\*\*Row 12 reaches every restatement of an accepted claim\.\*\*'
assert_present 'the hub points the gate result line at the rework bounds' \
  'skills/research/SKILL.md' 'what you re-ran\); rework bounds: "Effort, source breadth"'
assert_absent 'no file leaves run-owned rows unbounded' \
  'no limit on iterations'
if [[ -f "$PLUGIN_ROOT/scripts/check-restatement-labels.py" ]]; then
  pass 'the restatement checker ships'
else
  fail 'the restatement checker ships'
fi

assert_present 'artifact-shape makes handoff lines ID pointers with labels only' \
  'skills/research/context/artifact-shape.md' '^So the Summary, the Settled list and the rest of the handoff are ID pointers with their labels'
assert_present 'artifact-shape bans sweep words on index lines that name a claim ID' \
  'skills/research/context/artifact-shape.md' 'carries no sweep word \(`every`, `all`, `none`, `only`\)'
assert_present 'artifact-shape runs the restatement check fail-closed at the researcher' \
  'skills/research/context/artifact-shape.md' '^It fails closed: the researcher runs it before hand-back'
assert_absent 'no file calls the restatement check advisory' \
  'restatement check (is|stays) advisory|advisory for now'
assert_present 'artifact-shape declares claim_kind in the claim header' \
  'skills/research/context/artifact-shape.md' '^ {4}claim_kind: behavior +# content \| behavior'
assert_present 'artifact-shape declares source_owner in the claim header' \
  'skills/research/context/artifact-shape.md' '^ {4}source_owner: '
assert_present 'artifact-shape names the eligibility checker' \
  'skills/research/context/artifact-shape.md' 'scripts/check-claim-eligibility\.py` fails a claim missing either'
assert_present 'dispatch.md runs both checks fail-closed at the researcher' \
  'skills/research/context/dispatch.md' '^\*\*They fail closed at the researcher\.\*\*'
assert_present 'dispatch.md runs the eligibility check as one plain command' \
  'skills/research/context/dispatch.md' '^"<plugin-root>/scripts/check-claim-eligibility\.py" <that index.s directory>$'
assert_present 'the hub runs both checks as acceptance-gate step 5' \
  'skills/research/SKILL.md' '^5\. \*\*Restatements and claim eligibility are graded by script'
assert_present 'the researcher requires both checks to exit 0 before hand-back' \
  'agents/researcher.md' '^\*\*Both write-time checks exit 0 before you hand back\.\*\*'
assert_present 'the researcher fixes and re-runs on a non-zero exit' \
  'agents/researcher.md' '^A non-zero exit means fix and re-run'
assert_present 'the hub scales verification to the evidence use' \
  'skills/research/SKILL.md' '^\*\*Verification scales to the evidence use\.\*\* Under `Evidence use: internal`, the verifier grades rows 4, 7 and 12 only for the claims a stated decision cites'
assert_present 'the hub runs no rework round under internal' \
  'skills/research/SKILL.md' 'At `low`, and at any budget under `Evidence use: internal`, a verifier FAIL'
assert_present 'the hub keeps one rework round under publish' \
  'skills/research/SKILL.md' 'Under `publish`, medium and above return a FAIL row to its phase'
assert_present 'dispatch.md scales the verifier brief to the evidence use' \
  'skills/research/context/dispatch.md' '^   \*\*Scale it to the evidence use\.\*\* Under `Evidence use: internal`'
assert_present 'dispatch.md names the decision claims on a Claims: line' \
  'skills/research/context/dispatch.md' '^   Claims: <id>\[, <id>…\]$'
assert_present 'dispatch.md runs no rework round under internal' \
  'skills/research/context/dispatch.md' '^   No rework round runs under `internal`'
assert_present 'the verifier contract documents an optional Claims: field' \
  'agents/research-verifier.md' '^- \*\*Claims\*\* \(optional\):'
assert_present 'the verifier returns the claims it graded' \
  'agents/research-verifier.md' '^claims_graded: all '
assert_present 'parent-contract-verification skips rework under internal' \
  'reference/parent-contract-verification.md' '^`evidence_use: internal`, which does not resume the researcher'
assert_present 'dispatch.md exempts a claim-free, ID-only synthesis from the verifier' \
  'skills/research/context/dispatch.md' '^\*\*A slice-root synthesis that adds no claims and cites by ID needs no verifier\.\*\*'
assert_present 'dispatch.md checks a claim-free root against its sub-slices by script' \
  'skills/research/context/dispatch.md' '^"<plugin-root>/scripts/check-restatement-labels\.py" <slice root> --sub-slice <sub-slice>'
assert_present 'dispatch.md records skipped (cost) on an exempt root' \
  'skills/research/context/dispatch.md' 'On exit 0, write `verification: skipped \(cost\)` into the root index,$'
assert_present 'the hub exempts a claim-free, ID-only synthesis from the verifier' \
  'skills/research/SKILL.md' 'A slice-root synthesis that adds no claims and cites by ID needs no verifier'
assert_absent 'no file sends a claim-free synthesis to the verifier on row 12 alone' \
  'takes the verifier on row 12 only|for row 12 alone when it adds no claims'
assert_present 'setup prints the eligibility checker allow rule' \
  'skills/setup/SKILL.md' 'Bash\("\$\{CLAUDE_PLUGIN_ROOT\}/scripts/check-claim-eligibility\.py" \*\)'
assert_present 'parent-contract-verification lists the eligibility checker allow rule' \
  'reference/parent-contract-verification.md' 'check-claim-eligibility\.py'
assert_present 'research evals cover internal-tier verification' \
  'skills/research/evals/evals.json' '"name": "internal-evidence-use-verifies-decision-claims-without-rework"'
assert_present 'research evals cover the claim-free synthesis exemption' \
  'skills/research/evals/evals.json' '"name": "claim-free-synthesis-needs-no-verifier"'
for script in check-claim-eligibility.py check-claim-eligibility.test.sh; do
  if [[ -f "$PLUGIN_ROOT/scripts/$script" ]]; then
    pass "$script ships"
  else
    fail "$script ships"
  fi
done
assert_present 'artifact-shape makes a sidecar line quote the claim it cites' \
  'skills/research/context/artifact-shape.md' '^\*\*A sidecar line that cites a claim quotes it verbatim\.\*\*'
assert_present 'artifact-shape gives the one quote form' \
  'skills/research/context/artifact-shape.md' '`M1 \(HIGH \(single source\)\): "<claim>"`'
assert_present 'the checker matches each quote against its claim' \
  'scripts/check-restatement-labels.py' '<id> quote does not match its claim$'
assert_present 'the checker fails a sidecar line that cites a claim unquoted' \
  'scripts/check-restatement-labels.py' '<id> cited without its claim quoted verbatim$'
assert_present 'the researcher quotes claims in sidecar lines' \
  'agents/researcher.md' 'A sidecar line that names a claim.s ID quotes its `claim:` text'
assert_present 'the checker fails an abstract that quotes none of its claims' \
  'scripts/check-restatement-labels.py' '<sidecar>:<line>: abstract quotes none of its claims$'
assert_present 'the checker fails an index abstract line that differs from its sidecar' \
  'scripts/check-restatement-labels.py' "<index>:<line>: abstract line differs from <sidecar name>'s abstract$"
assert_present 'artifact-shape gives the index abstract bullet form' \
  'skills/research/context/artifact-shape.md' 'as one bullet per sidecar: `- <section>: <abstract>`'
assert_present 'the verifier grades ID-less table rows and lead-in scope' \
  'agents/research-verifier.md' 'Two cases are graded by you, not by'
assert_absent 'no file exempts sidecar bodies from the restatement check' \
  'Sidecar bodies are where a claim is said in full'

assert_present 'the intent header declares author_kind on a source' \
  'skills/trace-intent/context/artifact-shape.md' '^ {8}author_kind: owner-quote +# owner-quote \| agent-relay$'
assert_present 'artifact-shape says author_kind is who wrote the words' \
  'skills/trace-intent/context/artifact-shape.md' '^## `author_kind` says who wrote the words$'
assert_present 'artifact-shape treats a source it cannot tell about as an agent relay' \
  'skills/trace-intent/context/artifact-shape.md' '^- \*\*You cannot tell\*\*: `agent-relay`'
assert_present 'artifact-shape makes Direct need an owner-quote source' \
  'skills/trace-intent/context/artifact-shape.md' '^\*\*A `Direct` claim needs at least one `owner-quote` source\.\*\*'
assert_present 'the tracer tags each source with who wrote its words' \
  'agents/intent-tracer.md' '^\*\*Tag each source with who wrote its words'
assert_present 'the tracer requires the check to exit 0 before hand-back' \
  'agents/intent-tracer.md' '^\*\*The author-kind check exits 0 before you hand back\.\*\*'
assert_present 'the tracer runs the check as one plain command' \
  'agents/intent-tracer.md' '^"\$\{CLAUDE_PLUGIN_ROOT\}/scripts/check-author-kind\.py" <memory-slice path>$'
assert_present 'the outcome gate covers an inline trace' \
  'skills/trace-intent/SKILL.md' '^- `"\$\{CLAUDE_PLUGIN_ROOT\}/scripts/check-author-kind\.py" <the slice>` exits 0\.$'
assert_present 'the acceptance gate re-runs the check as a step' \
  'skills/trace-intent/context/dispatch.md' '^3\. \*\*The author-kind check re-runs on disk\.\*\*'
assert_present 'the acceptance gate runs the check as one plain command' \
  'skills/trace-intent/context/dispatch.md' '^ +"<plugin-root>/scripts/check-author-kind\.py" <the retained memory-slice path>$'
assert_present 'the by-value rung re-runs the check too' \
  'skills/trace-intent/context/dispatch.md' '^steps 2 and 3 above'
assert_present 'setup prints the quoted author-kind allow rule' \
  'skills/setup/SKILL.md' '^ +Bash\("\$\{CLAUDE_PLUGIN_ROOT\}/scripts/check-author-kind\.py" \*\)$'
assert_present 'setup prints the unquoted author-kind allow rule' \
  'skills/setup/SKILL.md' '^ +Bash\(\$\{CLAUDE_PLUGIN_ROOT\}/scripts/check-author-kind\.py \*\)$'
assert_present 'setup counts twelve gate allow rules' \
  'skills/setup/SKILL.md' 'compare it with these twelve rules'
assert_present 'parent-contract-verification lists the quoted author-kind allow rule' \
  'reference/parent-contract-verification.md' '"Bash\(\\"<plugin root>/scripts/check-author-kind\.py\\" \*\)",$'
assert_present 'parent-contract-verification lists the unquoted author-kind allow rule' \
  'reference/parent-contract-verification.md' '"Bash\(<plugin root>/scripts/check-author-kind\.py \*\)",$'
assert_absent 'no spawn passes model only when a config layer moves the role off its pin' \
  'moves the [a-z-]+.s role off its pin'
for skill in explore research trace-intent; do
  assert_present "$skill SKILL.md passes the routed model and effort on every spawn" \
    "skills/$skill/SKILL.md" 'routed `model` and `effort`'
done
assert_present 'parent contract passes the routed effort on every spawn' \
  'reference/parent-contract.md' "variant's .effort. as .effort., and its model as .model. unless its .omit_model. is true"
assert_present 'parent contract cost note links the costs doc' \
  'reference/parent-contract.md' '\[Manage costs\]\(https://code\.claude\.com/docs/en/costs\)'
assert_absent_in 'explorer.md names no pull request number' \
  'agents/explorer.md' '#[0-9]{3,}'
assert_absent_in 'explorer.md names no harness version' \
  'agents/explorer.md' '[0-9]+\.[0-9]+\.[0-9]+ \(Claude Code\)'
assert_present 'parent contract harness facts hold the path-scoped instructions probe' \
  'reference/parent-contract-verification.md' '^### A non-fork subagent receives path-scoped instructions only on a covered read$'
for script in check-author-kind.py check-author-kind.test.sh; do
  if [[ -f "$PLUGIN_ROOT/scripts/$script" ]]; then
    pass "$script ships"
  else
    fail "$script ships"
  fi
done

printf '\n'
if [[ "$fails" -eq 0 ]]; then
  printf 'All contract assertions passed.\n'
  exit 0
fi
printf '%d contract assertion(s) failed.\n' "$fails" >&2
exit 1
