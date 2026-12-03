# The pr-merge lane: risk and verdict

- The raw `updatedAt` is not read: any account that can comment moves it. Another account's
  activity therefore never keeps the pull request from going idle, except a changes-requested
  review (owner decision Q30) by an OWNER, MEMBER or COLLABORATOR (`author_association`; on a
  public repository anyone else's would hold every pull request), which counts like a trusted
  account's. A trusted account's comment, such as a person's request to wait,
  still refuses. A timeline or check suite listing
  that cannot be read whole, a head with no such suite on its branch, a listed event whose actor
  id cannot be read, or a counted event's unreadable time is not idle. While the
  lane's own merge-queue entry holds it at the current head (the lanes App
  enqueued it, its newest unedited pin comment names that head, and no other author has commented
  or submitted the newest review since that pin), recent trusted activity does not refuse; any
  other comment or review after that pin refuses again, as does an unreadable one. The same holds
  after the lane's own whole-review request at the current head: while the lanes App's newest
  reasons comment records a request at that head, the App's newest conversion to draft falls
  within `CONVERT_WINDOW` of the record's time (so an edited record time excuses nothing), and no
  person has commented, reviewed or commented inline since the record's time, recent activity
  does not refuse (`lane_toggled_at_head`); bots do not count. The head commit test and every
  hold still apply, and a draft still refuses. A person's merge-queue enqueue that the queue
  removed for failed checks also excuses
  both idle tests ([Adoption](../operations/adoption-onboarding.md)). The decision records it as `eligibility.adoption`
  (`idle-owner:<hours>h`, or `requeue-after-ejection`);
  every other gate applies unchanged. Any other author refuses `not-lane-authored`, and an owner pull
  request that is not adopted refuses `not-adopted:<reason>`. The candidate listing adds each
  trusted actor's open pull requests by its login on the list.

- **Verdict criterion.** No promotion evidence is read. The merge criterion is the pr-verify
  verdict at the head ([Verifier verdict](verifier-verdict-trigger-and-spec.md)), which binds to that one closing
  issue and its trusted spec, so with a rung above off the gate refuses
  `verifier-verdict-not-required` unless `merge.require-verifier-verdict` is true, and the schema
  rejects such a config. The lane starts with `merge.report-only: true`; the owner reads its
  reports and sets `false` to let it merge.
