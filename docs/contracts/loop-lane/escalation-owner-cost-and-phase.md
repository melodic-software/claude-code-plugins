# Owner standing direction on cost and phase

The owner's standing direction on cost and other stops (the owner's section 3), 2026-10-27, verbatim:

<!-- spellchecker:off -->
> "Cost, which comes to me: anything that can bill me. That means Azure, GitHub (larger runners, Actions minutes or storage on private repositories, paid storage or artifact retention beyond the free quota, plan or seat changes) and any other billing account."
>
> "Not cost, so spend it freely: model usage under the Claude subscriptions, and each account's promotional $200 API credits. Extra usage is off and spending limits are set on all 12 accounts, so reaching a limit stops work and never bills; treat it as a capacity limit."
>
> "A limit that protects the host, a rate budget or plan usage (such as a breaker or kill switch) is a safety limit, not such a stop."
>
> "Any other stop is a defect to fix, not a reason to ask me."
<!-- spellchecker:on -->

The owner's standing direction section 10, 2026-10-29, verbatim. The code-review and security
review lanes apply it through this repository's
[review policy](../../review/policy.md#risk) (formerly `owner-threat-model.md`):

<!-- spellchecker:off -->
> The only actors are me, our bots, our agents and our GitHub Apps. There are no outside contributors. Holds that guard against our own actors (path holds, trust-path holds, person-approval holds, bot-author holds, pin/repin ceremony) are friction, not security boundaries, and come off now.
>
> Section 3's "high/critical boundary" means only: a token or secret leaking, my accounts being compromised, or anything that bills me. Nothing else qualifies.
>
> Phase: maximum throughput until open issues and open PRs both reach 0. Hardening (re-adding holds, pins, reviews) is deferred to after that, as configuration edits.
<!-- spellchecker:on -->

**The phase's zero** counts open pull requests and open issues outside cordoned milestones. A
milestone in `cordoned-milestones` in
[`admission-rules.json`](../../../.github/scripts/lib/admission-rules.json), the one
place those names live, holds issues open on purpose, so they never hold the phase open. A drain
exit counts the same way ([invariants-pacing.md](invariants-pacing.md)). The owner's answer on 2026-11-04 (#13252), asked whether to exclude
the milestone from the count, with exclusion recommended:

<!-- spellchecker:off -->
> gjo w/ recomendations
<!-- spellchecker:on -->

Trust holds (untrusted provenance, an untrusted spec) are security controls the owner keeps, and so
is the issue lane's hold on a patch carrying a credential shape or not proven clear of one
(`patch-credential` and `scan-refused-output` in
`.github/scripts/work-resolve-issue/stop-routes.json`), a token-leak
path under section 10. A patch proven clear, or a fault that says nothing about credentials,
retries.

Intake triage keeps one more: text in an issue addressed to the triage run (its labels, its
rules or its output) rather than describing work, an injection attempt, stops for the owner
with the `needs-human` role label (rule 1 of the ci-workflows work-triage prompt,
`packages/automation-core/src/capabilities/work-triage/work-triage.md`, which `on-issue-triage.yml` calls via `triage-work-item.yml`). It
is none of the reasons as written, but the text tries to steer a lane, and loosening a security
control stays with the owner (owner decision 2026-10-29, #10517).

The `babysit-prs` merge gate keeps three more holds for the owner, each a reason
[`diff_risk.person_reasons`](../../../plugins/source-control/skills/babysit-prs/scripts/diff_risk.py)
names (the first two by owner decision 2026-10-30, #11020):

- A trusted-actor widening (`trust-gate:trusted-actors`): a newly trusted login is a path to
  compromise the owner's accounts.
- A file listing past the files API's cap (`files-capped`): the files past the cap stay unjudged,
  and no lane can read them. A listing a read did not finish (`files-incomplete`) is the lanes'
  to read again.
- A size limit that cannot be read, or a missing line limit in the local babysit lane
  (`limit-unreadable`): the gate reads the setting from the default branch, so no change on the held
  pull request can correct it.

In that risk score, a high path (a floor path, a configured denied path, or an aliasing path,
symlink, submodule or mode change) still holds a pull request but does not stop it for the owner,
who set no path restrictions. A review finding there stops for the owner only as a CRITICAL
security finding; an IMPORTANT or SUGGESTION one is reported and does not hold, and an unresolved
IMPORTANT thread does not keep a stale review-lane hold.
