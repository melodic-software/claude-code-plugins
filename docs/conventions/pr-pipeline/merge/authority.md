# Merge authority

`merge.authority` names the repository's one merge authority: `local-babysit`, the babysit wrapper
run by the local babysit lane (loop-lane), or `pr-merge`. When it is absent the authority is
`pr-merge`. The babysit wrapper merges only when it
reads the authority the wrapper runs as: `local-babysit` by default, `pr-merge` under
`--authority pr-merge` (below). `merge.report-only: true` makes that authority report each
decision and write nothing. `merge.rung` is a pacing cap: `off` merges nothing without a human,
and `merge` or `merge-reviewed` lets the authority merge. On the pr-merge lane both merge on the
verifier verdict; on the local babysit lane `merge-reviewed` also needs AI review to be blocking
(its promotion cells, below). `C2` and `C3` are accepted aliases for `merge` and `merge-reviewed`.
Neither authority reads a work class
([`work-classes.md`](../../../../plugins/autonomy/reference/guardrails/work-classes.md#merge-authorities-that-read-no-class)).

- `off` is the default. The first rung a repository adopts is `merge` (`C2`), together with
  `merge.diff-check`: the diff touches no denied path and stays under the size cap.
- No work class is read, and no class, missing class or diff shape caps the rung. The only
  class-named check is the untrusted-provenance hold: a pull request whose linked issue carries
  `provenance: untrusted` (any label naming untrusted work), or had it removed by a
  non-human, waits for a human, in the local babysit lane and when `enable-auto-merge` arms a
  lanes App pull request. The pr-merge lane merges on the verifier verdict
  ([The pr-merge lane](pr-merge-eligibility.md)).
- A rung rises only through a merged change to the config file. Under `pr-merge` it falls
  automatically: when the default branch fails after a lane merge, that lane's merge rights turn off
  through a repository variable that can only lower the rung, and a `needs-human` issue is filed.
  The local babysit lane falls through a demotion issue instead (below).
- A `pr-merge` merge needs a review verdict bound to the commit being merged. This is a
  precondition of the lane's own merge, not a required check. A lane merge commit, including one
  where the lane resolved conflicts, needs a fresh verdict on that commit before the merge. The
  local babysit lane accepts only evidence bound to the pinned head SHA (below).
- `merge.stack-landing` defaults to `manual`.
- A repository has one merge authority, Dependabot pull requests included: the pr-merge lane
  merges tier `auto` ones, and tier `review` ones once the pr-unblock lane's review activity
  leaves a merge verdict ([Dependabot pull requests](dependabot-tiers.md), below).
