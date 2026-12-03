# The pr-merge lane: author and reviews

- **Risk switches.** Each check below is a `merge.diff-check` setting that is off when absent:
  `denied-paths` (an empty list denies no path; a listed path makes the pull request ineligible),
  `high-path-floor` (true scores the manifest review HIGH; the fixed HIGH path floor scores
  either way while `path-holds` is true),
  `path-holds` (true holds a pull request for a changed path alone: the path floor, `denied-paths`
  and `review-path:` in the gate, enable-auto-merge's and ci-status's hold paths; absent or false
  holds none and the gate report lists each skipped hold as `risk.pathHoldsSkipped`),
  `max-changed-files` and `max-changed-lines` (absent is no cap). Path holds off leave an
  unreadable hold-path or file list holding nothing too. These `merge` switches beside them are off
  when absent: `pin-hold` (true holds a pull request whose lanes App pin names another head, and
  enable-auto-merge disarms one it armed), `verify-approval-lift` (true lets a trusted approval of
  the head lift a pr-verify hold or FAIL), `escalation-freeze-on-comment` (true keeps a lanes App needs-human label anyone commented,
  reviewed or labeled after) and `escalation-trusted-push` (true counts a moved head toward
  clearing a `workflow-staged`, CI-fix or `feedback-not-landed` escalation only when trusted people
  made every push; false also counts a push by our own bots, never one by an account off the
  trusted-actor list);
  ci-status, enable-auto-merge and clear-escalations log each hold or lift a switch turned off.
  `lane-source-hold` is on when absent (true leaves a trusted person's pull request that changes a
  lane source pr-review-main reviews for a person to merge; this repository sets it true, because
  pr-review-main is the only review of a lane source and no reader gates its findings).
  `vouch-provenance-hold`, read by the babysit gate at the default branch head, makes a bot's or
  App's act undo a person's vouch when true: applying the merge opt-in label or the issue's
  admission label, or retitling or editing a write-access person's issue; absent or false, the
  gate logs each such act and refuses on none. Every gate
  reads these hold switches and `untrusted-removal-bot-hold` by merge-holds.mjs `HOLD_SWITCHES`: only true is on and only false
  is off, each written all lowercase, capitalized or all uppercase, quoted or not; absent,
  unreadable or any other value takes the switch's default (true for
  `untrusted-removal-bot-hold` and `lane-source-hold`, false for the rest). This repository sets
  `high-path-floor: false` (owner direction 2026-10-24) and `path-holds: false` (owner decision
  Q15, 2026-10-29, until open issues and pull requests reach zero); the non-author verifier verdict, both AI review lanes, `ci-status` and the post-merge revert breaker gate the rest. It
  leaves the rest off (owner decision,
  2026-10-17). The local babysit lane reads `high-path-floor` and `path-holds` too, and keeps
  both caps. `c2-contradictions` is deprecated and has no effect: the risk score reads no work class.
  The schema still accepts it so existing configs validate, and a gate report whose config sets it
  carries a `configNotes` entry saying so. The review evidence, the security lane's CRITICAL findings, the
  cost hold and the trusted-actor widening hold still count.
