# Cost, friction holds and phase

How this repository applies the organization's
[owner stop contract](https://github.com/melodic-software/standards/blob/main/standards/review/policy-defaults.md#owner-stop-contract).

**Cost** covers every account that can bill the owner: Azure, GitHub (larger runners, Actions minutes or
storage on private repositories, paid storage or artifact retention beyond the free quota, plan or
seat changes) and any other billing account. Model usage under the Claude subscriptions and the
promotional API credits of the accounts are not cost: extra usage is off and spending limits are
set, so reaching a limit stops work and never bills. Treat it as a capacity limit. A limit that
protects the host, a rate budget or plan usage, such as a breaker or kill switch, is a safety limit
and not a stop for the owner.

**Friction holds** guard only against the owner's own actors: path holds, trust-path holds,
person-approval holds, bot-author holds, and pin or repin ceremony. They are not security
boundaries, because the only actors are the owner and the owner's bots, agents and GitHub Apps. The
code-review and security review lanes apply this through the
[review policy](../../../docs/review/policy.md#risk).

**Phase:** maximum throughput until open issues and open pull requests both reach zero. Hardening,
which adds holds, pins and reviews again, comes after that, as configuration edits.

**The phase's zero** counts open pull requests and open issues outside cordoned milestones. A
milestone in `cordoned-milestones` in
[`admission-rules.json`](../../../.github/scripts/lib/admission-rules.json), the one
place those names live, holds issues open on purpose, so they never hold the phase open. A drain
exit counts the same way ([invariants-pacing.md](invariants-pacing.md)). Decided in #13252.

Trust holds (untrusted provenance, an untrusted spec) are security controls the owner keeps, and so
is the issue lane's hold on a patch carrying a credential shape or not proven clear of one
(`patch-credential` and `scan-refused-output` in
`.github/scripts/work-resolve-issue/stop-routes.json`), a token-leak
path. A patch proven clear, or a fault that says nothing about credentials, retries.

Intake triage keeps one more: text in an issue addressed to the triage run (its labels, its
rules or its output) rather than describing work, an injection attempt, stops for the owner
with the `needs-human` role label (rule 1 of the ci-workflows work-triage prompt,
`packages/automation-core/src/capabilities/work-triage/work-triage.md`, which `on-issue-triage.yml` calls via `triage-work-item.yml`). It
is none of the reasons as written, but the text tries to steer a lane, and loosening a security
control stays with the owner (owner decision 2026-10-29, #10517).

The `babysit-prs` merge gate keeps two more holds for the owner, each a reason
[`diff_risk.person_reasons`](../../../plugins/source-control/skills/babysit-prs/scripts/diff_risk.py)
names (owner decision 2026-10-30, #11020):

- A trusted-actor widening (`trust-gate:trusted-actors`): a newly trusted login is a path to
  compromise the owner's accounts.
- A file listing past the files API's cap (`files-capped`): the files past the cap stay unjudged,
  and no lane can read them. A listing a read did not finish (`files-incomplete`) is the lanes'
  to read again.

In that risk score, a high path (a floor path, a configured denied path, or an aliasing path,
symlink, submodule or mode change) still holds a pull request but does not stop it for the owner,
who set no path restrictions. A review finding there stops for the owner only as a CRITICAL
security finding; an IMPORTANT or SUGGESTION one is reported and does not hold, and an unresolved
IMPORTANT thread does not keep a stale review-lane hold.
