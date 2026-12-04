# audit-instructions: when dispatch is unavailable

Phases B and C **require** fresh-context, non-fork subagent dispatch. When the Agent tool is
blocked, unavailable, or the session cannot spawn subagents (including a nested session at the spawn-depth limit; Pointer: when this skill runs inside a subagent, fetch [subagents: let subagents spawn their own subagents](https://code.claude.com/docs/en/sub-agents#let-subagents-spawn-their-own-subagents) live):

1. **Disclose in the report header** which phases ran inline, which were skipped, and why dispatch
   was unavailable, so a run that skipped verification is distinguishable from a verified one.
2. **Mark unverified proposals.** Every removal or rewrite without an independent verifier carries an
   `(unverified)` marker in the findings table and is never surfaced as a confident removal.
3. **Extend the cost line.** The Phase D cost line lists phases that did not run and names the
   verification mode per surface (`verified` | `inline` | `skipped`).
