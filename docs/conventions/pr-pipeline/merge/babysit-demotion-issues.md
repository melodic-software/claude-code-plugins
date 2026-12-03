# The local babysit lane: demotion issues

- The record's creation is the clear time. (2) A pull request that references the record merges
  into `main` of this repository after it was filed, at a merge commit on main's history; the
  reference was made no later than the merge by a person with write access or the agent identity
  (anyone can mention the record in a comment on a pull request, merged or not, which also makes a
  reference); and the
  record's own condition holds at that merge commit: a canary record's counted lines are in the tree
  there, or, when its block says the merge deleted nothing (the canary failed on its self-test,
  replay or restoration step), a canary push run passed there; the pull request reads back, for a
  read-back record, which can happen only when a pin exists for that merge (while the record holds
  the rung is off and the wrapper pins nothing); a revert record needs nothing more, since the
  referencing merge confirms the revert. The earliest such merge is the clear time. A failed read,
  more than 100 references or more than 100 comments lifts nothing. The lift block is one line,

- `<!-- lift-content v1 {"paths": {...}} -->`, holding per path the first 12 hex digits of each
  deleted line's SHA-256 and how often it was deleted (`babysit_lift.py`). The alert writes it into
  a revert record from the lines its revert commits deleted, and into a canary record from the
  lines `scripts/check-silent-revert.sh` attributes to a culprit in the pushed commits (its

- `DELETED_SINK`). That same scan's `REMOVED_BY_SINK` lists the pushed commits whose scan fired,
  and a canary record names their pull requests, not the push head's; when no scan names one and
  the push holds more than one commit, it names none. For a canary record `babysit_postmerge.py --remediate` filed first, the alert
  posts the block as a comment, which counts when github-actions[bot] or the agent identity wrote
  it and nobody edited it. The one exception is a canary record with no block, because the pushed
  commits are not in main's checkout or were not all read (more than 20 since the previous canary
  push run's head, or that head unreadable or off the push's history), the scan could not run, or the block passed 40,000
  characters: no lane can tell what was deleted, so only a person's close clears it. On each completed scheduled full run on main, `close-cleared` runs

- `babysit_lift.py close` from main's checkout, which comments on, removes the human-gated label
  from and closes as completed each open canary, revert or read-back record either filer opened
  that has lifted by that same rule; post-merge-failure canary records lift and close the same
  way. A push to main files a `revert` record when one
  of its commits names a pull request it reverts and the lanes App enqueued that pull request or
  its enqueuer cannot be read; a revert of one a person enqueued files nothing, and one on a
  record-mode path gets labels only ([Merge paths](../operations/merge-paths.md)). The file-demotion-issue job
  finds the revert and hands the record, through its job outputs, to the `file-revert` job, whose
  token holds `issues: write` alone; that job re-reads the revert records and files nothing when
  one already lists every revert commit. A commit names it
  on a line of its squash message: `Reverts` (optionally after a `-` or `*` bullet) followed by `#N`
  or `<owner>/<repo>#N` references, each counted; a GitHub revert-button subject

- `Revert "... (#N)" (#M)`; or `This reverts commit <sha>` or the red-main bot's
