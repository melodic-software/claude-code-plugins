# Verifier verdict: head and base checks

- a counted `fail` at the head that is not superseded (the next item), with counted `fail`
  verdicts at `merge.max-verify-fails` (default 3) or more distinct heads of the pull request, tied
  as in the item after next, that head included, refuses (`verify:repeated-fail`). `fail` verdicts
  at other heads alone never cap: a head whose newest verdicts pass, or whose `fail` is superseded,
  goes on to the items below (owner decision Q245, 2026-11-20). A value that is not a count of 1 or
  more, an empty or non-scalar one included, is 1, so any `fail` standing at the head caps. Before a
  `fail` at the head decides, counted `fail` verdicts of other pull requests in this repository,
  for its linked issues, count too, at their own heads, unless that pull request merged or is a closed lanes App
  attempt, so a second pull request for the same issue, closing or `Refs:`, does not reset the
  count. Every `fail` of such a pull request that closes one of the issues counts. Every counted
  `fail` of one whose name carries the issue counts too, from the listing the gate already reads:
  pr-verify names a `fail` with a `Refs:` issue as with a closing one, so this is how a `Refs:` pull
  request's `fail` verdicts count, and a pull request no issue lists has its state read, once per
  reader and only when one of its `fail` verdicts could count (a failed read refuses
  `verify:unreadable`). Such a `fail` whose run cannot be read
  refuses `verify:unreadable`. Editing a pull request's body never lowers a count its `fail`
  verdicts added, so a hostile pull request that names an issue only to inflate its cap is undone
  by deleting its `fail` artifacts. The gate reads no issue
  timeline, so cross-references to an issue, which anyone can add, hold nothing. A plain `fail`,
  which pr-verify writes when the issues fit no name (more than 10, or a number of 11 digits or
  more), still counts for its own pull request and at the head, but not toward another pull
  request's cap for those issues; it is rare, and the per-pull-request cap still bounds it. A pull
  request whose `fail` names do not carry the issue is otherwise not counted. More than 50 pull
  requests that claim to close one issue make every pull request for that issue refuse
  `verify:unreadable`: a hold, not a way past the cap. A fresh attempt starts its own count (owner
  decision 2026-10-29): a merged pull request's `fail` verdicts, and a lanes App pull request's
  once it is closed unmerged, whoever closed it, never count against another pull request. Closing
  any other pull request resets nothing, so its author cannot re-roll the verifier by closing and
  reopening. Of the `fail` verdicts that remain, only those uploaded after the newest of the lanes
  App's capped-close records (`<!-- verify-capped-close pr=<n> ... -->` as its first line, parked
  or not, written by the App and edited by no one else, so a forged one resets nothing) on at
  least one linked issue they are for count: a record on one issue ends no attempt at another, and
  no other close moves that floor. An unreadable `fail` holds the same way: one uploaded before the
  record on every issue its pull request is for refuses nothing. This cap and the carry-forward
  below bound pushing to one pull request until the verifier passes once;
  `merge.verify-cap-attempts` (default 1) bounds how many fresh attempts the pr-merge lane starts
  per issue, and past that many it parks the issue instead. A lanes App pull request closed by hand
  is not counted against that bound. Closing a newly filed duplicate issue instead starts the count
  of other pull requests again; a pass then needs that issue written by a trusted human, as below;
