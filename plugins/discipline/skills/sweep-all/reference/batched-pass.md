# The batched pass

The five steps full-batch mode runs once the inheritance preflight in
[`inheritance-preflight.md`](inheritance-preflight.md) has proved the fan-out inherits. Recorded as
a declared delta from the shared correction loop, per [`../SKILL.md`](../SKILL.md). Session-start
digest mode never runs any of it.

Recorded here as a **declared delta** per the shared method doc's
declared-delta rule (this runbook is not a corrector, but it orchestrates the
shared loop across members and diverges from its per-corrector
"correct forward now" step, so the divergence is part of this skill's
contract, not silent drift). Two divergences are declared: the **inserted
preflight** above, which sits before this list's step 1 and gates the whole
pass, and the split below. The shared loop has each corrector run steps 1–3
itself, in its own context. This runbook **splits** them: the audit
(steps 1–2) runs in per-corrector subagents, except `tighten-your-output`,
which audits on the main thread after the other corrections land (step 4);
the correction (step 3) is collected and applied once on the main thread,
serialized in rank order.
Rationale: a dozen disciplines each correcting forward independently in one
context recreates the salience dilution this plugin exists to fix, and a
merged pass lets order matter. The shared method's Non-negotiables are
unchanged and bind every member.

1. **Fan out, audit-only**, after the preflight above has proved inheritance.
   For each in-scope corrector except `tighten-your-output` (step 4 runs it
   last, on the main thread), dispatch a
   conversation-inheriting **fork** subagent, the Agent tool's
   `subagent_type: "fork"`, because the audit must read this conversation; a
   typed subagent and a skill-level `context: fork` are not used for it (what
   each one starts with: fetch
   [How forks differ from other subagents](https://code.claude.com/docs/en/sub-agents#how-forks-differ-from-other-subagents)
   live). The dated record for every fork claim in this pass is
   [`inheritance-preflight.md`](inheritance-preflight.md), whose stamp opens
   that file. The forks read the live working tree. Do not isolate them
   (see Gotchas: isolation would hide the uncommitted work in flight, which is
   usually the thing under audit). **Arm the structural write guard first:** before
   dispatching the canary or any audit fork, run
   `node "<plugin-root>/scripts/sweep-audit-guard.mjs" arm --cwd "$PWD" --data-dir "<plugin-data>"`
   (passing `SKILL.md`'s substituted `${CLAUDE_PLUGIN_DATA}` explicitly so the Bash command and the
   `PreToolUse` hook share the exact same marker directory) on the main
   thread. While armed, `hooks/sweep-all-write-guard.mjs` structurally denies `Write`, `Edit`,
   `NotebookEdit`, `MultiEdit`, and mutating `Bash`/`PowerShell` calls from any subagent
   (`agent_id` present) targeting this working tree, and records the pre-audit working-tree
   digest. If a fork somehow still mutated the tree (for example with the hook disabled), treat
   the output as untrusted and stop rather than correct on top of it. Instruct
   each fork: answer the preflight's inheritance-proof question first, then
   load exactly this one corrector's
   `SKILL.md`, run shared-loop steps 1–2 only (re-anchor + self-audit), never
   its fan-out tier (no subagent dispatch, whatever argument or trigger the
   corrector would otherwise act on; a fan-out that would fit becomes a ledger
   entry recommending a direct run), make no writes, and return a findings
   ledger. Each ledger entry carries the
   concrete located finding and the remedy this corrector would apply for it
   (the shared loop's step-3 corrective action, *described* not performed. The
   fork still writes nothing), or "clean (unconfirmed)", since a fork cannot
   spawn the method doc's conditional step 2 confirmation. Capturing the proposed
   remedy in the audit is what gives step 3 the reporter→remedy data to key on;
   a ledger of bare violations would leave the dedup with nothing to preserve.

   **Wave sizing, budget, and what counts as a failure.** Prefer one wave:
   dispatch every in-scope member together, so no member's ledger is in the
   transcript when another member spawns. That independence is load-bearing,
   not decoration. Step 3's dedup and step 4's ordering both assume the
   ledgers were formed without seeing each other, and a fork inherits
   everything the session holds at the moment it spawns. Splitting the fan-out
   is what breaks it, so do not import the members' fan-out tiers' "roughly a
   dozen" wave: it is calibrated for cheap fresh-context subagents that carry no such
   invariant.

   One wave is usually possible. Size it against the session's concurrent
   subagent limit, never against `CLAUDE_CODE_MAX_TOOL_USE_CONCURRENCY`, and
   count the subagents the session already holds against that limit: the
   one-wave rule needs every member to spawn. For the limit's default, what
   counts against it, which sessions are exempt, and how it differs from the
   tool-use setting, read
   [Concurrent subagent limit](https://code.claude.com/docs/en/sub-agents#concurrent-subagent-limit)
   live, through the shared docs lookup
   (the discipline plugin's `scripts/fetch-docs.sh --cache`, following its
   `reference/docs-lookup-procedure.md`; both sit two levels above this
   skill's directory), rather than
   from this file. The concurrent subagent
   and depth limits are the only ones to plan around.

   - **Pointer**: when planning the wave against these limits, fetch the
     `CLAUDE_CODE_MAX_TOOL_USE_CONCURRENCY`,
     `CLAUDE_CODE_MAX_SUBAGENTS_PER_SESSION` and
     `CLAUDE_CODE_DISABLE_BACKGROUND_TASKS` rows of
     [Variables](https://code.claude.com/docs/en/env-vars#variables) and
     [Concurrent subagent limit](https://code.claude.com/docs/en/sub-agents#concurrent-subagent-limit)
     live; correlate with <https://code.claude.com/docs/en/whats-new/2026-w32>.

   - **Pointer**: when deciding whether the session running this pass can
     spawn forks at all, fetch
     [Turn fork mode off](https://code.claude.com/docs/en/sub-agents#turn-fork-mode-on-or-off)
     live.

   So even a fully-admitted set, every core plus every situational corrector, dispatches in one wave in an
   otherwise-quiet session.

   **Never drop a relevant corrector to fit a budget.** Membership resolution
   decides what is in scope; concurrency decides only when it runs. If the
   session already holds enough subagents that the full set cannot be
   dispatched, wait for capacity and then dispatch it whole. Split only if that
   is not possible, and then **say so in the report**: every member in a later
   wave inherits the earlier waves' ledgers and can be anchored by them. That
   is a real weakening of the independence the dedup relies on, disclosed, not
   hidden. Only a split fan-out needs per-wave checkpointing of the collected
   ledgers (the mid-run checkpoint `recheck-against-upstream`'s fan-out tier
   performs); a
   single wave has no partial state to lose.

   **Retry, and what counts as a failure.** Retry only a failed subset, once, and **failure includes a ledger returned without verified inheritance
   proof**, not only an errored dispatch: a fabricated ledger is the exposure
   the retry rule exists for. One dispatch error is explicitly not a retryable
   failure: a spawn refused at the concurrent subagent limit. For that error's
   wording and how the harness handles it, read
   [Concurrent subagent limit](https://code.claude.com/docs/en/sub-agents#concurrent-subagent-limit)
   live. That is a capacity race, not a failed audit. Wait for
   capacity and dispatch, rather than retrying into the same wall. A retry is anchored by construction, one wave or
   many: it spawns after other members' ledgers have landed, so it inherits
   them. There is no un-anchored rerun available inside this conversation; re-running the whole pass would inherit more, not less, since every ledger
   is already in the transcript any new fork copies. So do not offer a clean
   rerun; report each retried member's ledger as anchored and weigh it as such.
   A member still unproven after its one retry is reported
   open, and the verified ledgers are kept and corrected. See the preflight's
   mid-fan-out rule; only a failed canary collapses the pass to the digest.
2. **Collect and verify-disarm** every ledger. Once all audit forks finish (or if the pass
   degrades or aborts), run
   `node "<plugin-root>/scripts/sweep-audit-guard.mjs" verify-and-disarm --cwd "$PWD" --data-dir "<plugin-data>"` on
   the main thread to disarm the write guard before step 4 and verify the working tree digest is
   unchanged (stop if exit 1: working tree mutated during the audit fan-out). Before step 3, a
   "clean (unconfirmed)"
   ledger on load-bearing work gets the method doc's step 2 confirmation
   when that step's condition holds (a shallow audit or high stakes):
   one fresh-context (non-fork) subagent per corrector, under the level SKILL.md
   resolves before this step. Its findings join that corrector's ledger, so they pass through step
   3's dedup and step 4's rank order like any other entry. Otherwise, and under
   `light` or `off`, the ledger stays "clean (self-audit only)".
3. **Dedup by root cause.** Before correcting, group ledger entries across
   correctors that name the same underlying finding. Distinct disciplines
   routinely surface one root cause as separate entries (e.g. a recall-based
   claim flagged independently by `do-your-research`, `recheck-against-upstream`,
   and `mind-your-maxims`). Group them into one finding carrying the union of
   their located evidence and, keyed by reporting corrector, the remedy that
   corrector asks for, a reporter→remedy mapping, not a flat remedy list beside
   a separate reporter list, so step 4 knows which remedy belongs to which rank.
   What dedup collapses is the
   re-analysis and the re-reporting of one root cause, not the corrective work:
   a shared root cause can demand more than one remedy that are not
   interchangeable (verifying or retracting the unsupported claim satisfies the
   research reporters, but `mind-your-maxims` may still require a reader-facing
   uncertainty disclosure), and every reporter's remedy is still applied. This
   grouping is the only place ledgers combine: the forks stay independent by
   design (no shared ledger across forks. That independence is what keeps each
   audit's perspective un-anchored), and grouping is by root cause, not by
   corrector. A finding only one corrector raised passes through unchanged.
   `tighten-your-output` has no ledger here: it audits after the corrections
   land (step 4), so its findings skip this grouping by design.
4. **Correct once, in rank order.** Walk the in-scope members, the core and
   situational correctors that ran (never-tier carries no rank and was already
   excluded at membership resolution). By ascending `discipline-batch-rank`,
   and correct forward each finding on the main thread now, the shared loop's
   step 3, batched. For a grouped finding, "once" means the root cause is
   analyzed and corrected in a single pass, not that its remedies collapse to
   one: apply every reporter's distinct remedy, each at its own reporting
   corrector's rank (so the research retraction and the `mind-your-maxims`
   disclosure both happen, in rank order), rather than dropping the
   lower-priority reporters' corrective work. The order:
   `use-your-skills` first (fix which skills govern the work) → evidence
   correctors (get the facts right) → structural correctors → `mind-your-maxims`
   (communication) → `tighten-your-output` dead last, so it never tightens
   text a later corrector rewrites. It had no fork in step 1: once every other
   correction has landed, run its shared loop here on the main thread, as a
   direct invocation would, so it audits the corrected text rather than the
   transcript the forks saw. Correcting on the main thread does not
   suppress the shared method's fresh-context escalation: where a finding's
   suspected drift source is this context's own judgment, re-derive it in a
   fresh-context (non-fork) subagent blind to that reasoning, per the method
   doc's Non-negotiable, the batch orchestrates the correction here, it does
   not waive that escalation; only a `light` or `off` verification level
   (SKILL.md) skips it, as the method doc says. (The fork *audit* inherits context on purpose:
   step 2 is a same-context self-audit; this carve-out is about step 4.)
5. **Report** one consolidated ledger: per corrector. Corrected / clean /
   open; a root-cause finding merged in step 3 is listed once, attributed to
   every corrector that reported it; a finding from the step 2 confirmation
   is listed under the corrector whose ledger it joined, marked as found by
   the confirmation; `tighten-your-output` listed under its own name, marked
   as audited on the main thread; plus which situational members ran versus
   were skipped, and which never-members exist for direct use.
