# The local babysit lane: merge execution

- **Merges in flight.** `merge.max-in-flight` (default 1) caps the identity's merge-queue entries
  plus its merged pull requests that have not passed the post-merge check. It is read at the default
  branch head once per cache window, not at the pull request's base (the base's value when that
  read fails), and read again uncached after an enqueue. The wrapper
  refuses at the cap, and an entry enqueued past it (another host's came first) dequeues itself. A
  red full run or canary run charges every unverified merge whose commit it contains, so a breakage
  found with several in flight demotes the rung and fails the post-merge check for all of them.
  The value is computed from `merge.in-flight-sizing`, measured burst rate, time in flight and
  lanes App spend, by `scripts/compute-max-in-flight.py`: the smaller of
  `ceil(peak-merges-per-hour * mean-minutes-in-flight / 60)`, Little's law at the burst rate, and
  `floor((app-hourly-limit * app-target-percent / 100 - app-peak-hourly-used) / (reader-runs-per-hour * app-calls-per-candidate))`,
  the candidate reads the lanes App's hourly target leaves room for, and at least 1. The gate
  reads a value above the schema's maximum as unset. A value above the merge-queue ruleset's
  `max_entries_to_build` needs no ruleset change: that setting throttles builds, not the queue's
  length, and this count also holds merges already out of the queue.

- **Quarantined suites.** A red full run on the default branch demotes only for a newly failing
  suite (a test file) in the affected set of the merges since the branch's last green full run:
  `scripts/plan-test-lanes.sh`, the pull request runs' selector, over the paths changed since that
  run's SHA, run from a worktree of that green SHA with no token in its environment, so no merge
  judged can narrow its own set. A window that changes the selector's own files, or a plan that
  picks no suite, has no set. A suite is named from its test leg's log, in a Python leg only from
  lines carrying the nonce that step prints; a failed job whose suites cannot be named (a token
  without GitHub's `Actions` read permission cannot read the log, so it names none), a set that
  cannot be computed, and the merge gate's own suites
  (`GATE_SUITE_PREFIXES` in `babysit_postmerge.py`) demote. A suite outside the set that
  failed again on a re-run also demotes, unless it passed on an earlier attempt of the same commit
  (it is non-deterministic) or a full run at the last green commit failed it on some attempt (the
  merges did not cause it).
  Any other suite outside the set
  demotes nothing, the window counts as verified (its `max-in-flight` slots free), and the suite
  is quarantined: an issue marked `<!-- post-merge-quarantine suite=<path> -->`, with no label
  and no assignee, filed by the agent identity's `--remediate` (whose issue starts intake triage)
  or by post-merge-file-demotion-issues.yml (which locks it and dispatches intake triage for it), so a
  lane picks it up. While that issue is open
  and younger than `merge.quarantine-days` (default 7, at most 30), the suite's out-of-set failures
  demote nothing; after that they demote again, even when the suite was already failing before the
  merge. An issue whose body was edited after filing, or whose title no longer names its marker's
  suite, excuses nothing from then on: the suite demotes until the issue is closed. Closing the
  issue ends the quarantine, and the suite's next failure outside the set files a new issue whose
  days start again, so closing an expired issue restarts its quarantine. A failure inside the set demotes whether or not the suite
  is quarantined, and an excused run gets no red-main report. Quarantine never changes a pull request's `ci-status` and starts no
  re-run.
