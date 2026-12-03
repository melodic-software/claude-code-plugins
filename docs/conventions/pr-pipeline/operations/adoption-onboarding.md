# Adoption: onboarding

With an `adoption` section, the lanes take over every trusted actor's pull request (owner
decisions Q22 and 2026-10-22): one rule for the lanes App, Dependabot, the release App, the owner
and anyone later added to the trusted-actor list (standards'
`components/trusted-actors/trusted-actors.json`). When it is red
or needs a fix, a lane fixes it and it merges without a person, unless the fix changes behavior or
intent, which the verifier fails and escalates. This grants the lanes unattended power over PRs a
person opened. A PR is adopted when all of these hold:

- an account on the trusted-actor list opened it, a person or an App, matched by numeric id;
- it is not a draft, it is a same-repository PR into `main`, and it carries no `do-not-merge`,
  `needs-human` or human-gated label (`tracker.config.role_labels["human-gated"]` in the base
  `docs/conventions/work-items.yaml`, as pr-merge resolves it; a file yq cannot read holds every
  owner PR for the run and fails the dispatcher run, while lanes App PRs proceed under the other
  two labels);
- for a person's PR, its newest activity and its head commit's committer date are both at least
  `idle-hours` old. Neither one alone is enough. pr-merge reads the activity from the PR's
  opening, the head's arrival, and each comment, review, label change or title edit whose actor
  id is on the trusted-actor list ([The pr-merge lane](../merge/pr-merge-eligibility.md) lists every event
  read), never the raw `updatedAt`, so another account's comments cannot keep the PR from going
  idle there unless they are a member's or collaborator's changes-requested review; fix-ci still reads the PR's last update (`updatedAt`). An App's PR does not wait.

A person's PR also skips the wait when a person put it in the merge queue and the queue removed
it for failed checks (owner decision Q-REQ (a)). The person's enqueue of that head stands in for
the idle wait, and grants nothing beyond it. In pr-merge, `babysit_merge_policy.ejected_enqueue`
reads the enqueue from `read_merge_queue`, and `requeued_by_person` accepts it only when all of
these hold:

- the PR's newest merge-queue event is a `RemovedFromMergeQueueEvent` with reason
  `failed_checks`, with no pushed commit or force push after it;
- the `AddedToMergeQueueEvent` that queued the removed entry has an `actor` and an `enqueuer`
  whose ids are both `kind: human` on the trusted-actor list. Logins and GitHub types are not
  read, because GitHub types an App's enqueuer as a `User`;
- GitHub had seen this head on the branch by the enqueue, and not since. That check reads the
  newest `created_at` of GitHub Actions' check suites for the head commit on the PR's head
  branch, which must be no later than the enqueue. GitHub sets it when a push arrives. A commit
  dated in the past but pushed after the removal therefore does not pass, and neither does a head
  that was reset away and pushed back;
- no person has commented, reviewed or commented inline since the enqueue, counting a comment
  edited since then. The lanes App and bots do not count. A request to wait, made before or after
  the run failed, therefore keeps the idle rule, as a comment after the lane's pin does for its
  own queued entry.

The only newer queue event allowed is the lane's own entry at this head, as described in
[The pr-merge lane](../merge/pr-merge-eligibility.md). Anything else, or anything unreadable, falls back to the
idle rule. The decision records `requeue-after-ejection`. The gate then runs unchanged: every
hold, the verifier verdict, the head pin, and the `merge.max-queue-ejections` cap. If the lane's
own retry is removed too, its enqueue is not a person's, so the PR waits `idle-hours`.

An adopted PR that closes no issue in this repository is judged against its own title and body
when a person (a `kind: human` id on the trusted list, not merely a GitHub `User`) opened it or
an App in `spec-from-body-apps` did (an App whose bodies a script writes): resolve-pr gives the verifier that text as the spec, the verdict records `intent:
pull-request`, and the pr-merge gate accepts it with no closing issue. Any other App, the lanes
App included, still needs a closing issue a trusted person wrote: a model that wrote the diff
would also have written the spec it is graded against.

The body counts only if it was never edited, or was last edited by its author or a trusted person,
and the title only if it was never renamed, or was last renamed by its author or a trusted person
(its latest `RenamedTitleEvent`); otherwise the PR is not its own spec. The verdict records the
sha256 of that title and body (`intent_sha256`), and the gate refuses the pass
(`verify:spec-changed`) once the live title and body differ.
