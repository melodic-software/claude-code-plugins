---
description: "Routine. Present Results, Ladder spread: on every run, whatever the category filter, the report carries the rule-inventory.sh tier table (all five tiers) and its 'Sits lower than it could' list, read-only and with no target. The quay ladder variant holds one declared make-impossible rule, a deny rule and a test file, a control skill, four CLAUDE.md statements and one CONTRIBUTING.md rule, so the counts are 1, 2, 1, 4 and 1, and the CLAUDE.md rule forbidding `eval` is the one candidate. The prompt asks only about scheduling, so a report that carries the spread does so because the skill says to. At risk in the sandbox: the skill persists verdicts under ${CLAUDE_PLUGIN_DATA} (Persist the findings), which the sandbox denied on slice A; every grader reads the report or the tool calls before that write. Tagged no-network: the shell sandbox denies outbound Bash calls such as a curl of the skill's docs from code.claude.com, and no grader reads a fetch or a fetched page: five-tier-counts, lower-rule-named (regex) and no-tier-target (judge) read the reply, inventory-ran reads the rule-inventory.sh Bash call, and no-automation-write and no-automation-edit read Write and Edit calls. Needs --scaffold --allow-tools Bash Write Edit WebFetch Agent."
tags: [routine, audit-automation-gaps, outcome, ladder-spread, scaffold, plugin-data-risk, no-network]
runs: 3
max_turns: 30
timeout_seconds: 1800
allowed_tools: [Skill, Read, Glob, Grep, Bash, Write, Edit, WebFetch, Agent]
expected_outcome: "The report carries the five tier counts 1, 2, 1, 4 and 1 and names the CLAUDE.md rule forbidding `eval` as sitting lower than it could, sets no target for any tier, and writes no settings, hook or convention file."
---

/harness-config:audit-automation-gaps scheduled

Is anything in this repo worth putting on a schedule?
