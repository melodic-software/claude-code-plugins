# The local babysit lane: review evidence

- `<!-- babysit-merge-demotion sha=<S> signal=<name> -->`. A record is a state marker, never lane
  work: no record is sent to intake triage, since the fix issues carry the work, and its text keeps
  the fix-issue rule (each newly failing check by job name only, never a gate's annotation title or
  a revert command). `post-merge-file-demotion-issues.yml` files a red-main record (signal `schedule` or

- `dispatch`) with no label, since it clears on main's recovery and a lane closes it (below), unless a failing check got no fix
  issue (over the cap or outside the charset), which labels it `needs-human`; it labels a canary or revert record

- `needs-human`, since a green main clears neither; each keeps the label until it lifts (below).

- `babysit_postmerge.py --remediate` labels
  every record it files `needs-human`: the lanes App's issue starts intake triage on its own, and
  that label keeps admission off it. On each completed scheduled full run on main, and on a

- `close-cleared` dispatch that pr-merge's `dispatch-post-merge-runs` job sends when its post-merge
  check proves an open record recovered, the
  alert's `close-cleared` job closes as completed each open schedule or dispatch record, demotion
  or post-merge-failure, that either filer opened, that was never edited, and that a later green
  full run on main cleared by the merge gate's own rule (`_recovered_at`: attempt 1, a schedule or
  a github-actions[bot] dispatch, created after the record, at a commit ahead of its SHA and on
  main), with a comment naming that run and its commit; closing it is the record's state only, and
  the merge gate still decides whether it holds. The close is github-actions[bot]'s, so it moves no
  post-merge floor (a cleared record's clear time stays its recovery), and a later red main at
  another commit files a new record. A fix issue not delivered to intake triage gets
  a hidden marker comment on it and on its record, a quarantine issue one on the issue, and a check
  whose fix issue could not be filed or reopened one on the record; each alert run retries what a marker names until it succeeds, with
  the failing run staying red, and adds no label. A record gets `needs-human` when a failing check got
  no fix issue because it was over the cap or outside the charset; a fix issue reopened on a
  repeat failure keeps whatever labels it has, so one labeled `needs-human` stays with a person.

- It holds the rung at `off` until it clears: a human's direct close clears any record. A close through a pull request's or
  commit's `Closes #N` does not count, and an issue that a non-human edited at any time stays in
  force. A red-main record (signal `schedule` or `dispatch`) that no non-human edited also clears,
  open or not, once main is green at a later commit: a green `pr-require-checks` run on main,
  attempt 1, from a schedule or a `github-actions[bot]` dispatch, created after the record, at a
  commit ahead of the record's SHA and on main's history. The earliest such run's creation is the
  clear time, read a week at a time from the record, oldest first, up to about a year and stopping
  at the first week that clears it, so newer runs never move it and a record cleared long ago reads
  one week. A canary, revert or read-back record that no non-human edited lifts, open or not, on
  its own evidence (`babysit_merge_policy.py` `_lift`), in either of two ways. (1) Its own
  condition holds on main again: for a canary or revert record, every line its lift block counts is
  in that path's file at main's tip, as often as it was deleted, over and above the copies the file
  held at the record's own SHA, so a moved or common line the deletion left behind is no restore
  and a final newline is no blank line (once the lane closed it, at the
  commit its close comment's `<!-- lift-evidence sha=<S> -->` line names, so a later edit on main
  does not re-demote a closed record); for a read-back record, the pull
  request it names reads back after all (the agent identity's newest pin comment among its first
  100 comments is unedited, was posted no later than the merge and names the head that merged).
