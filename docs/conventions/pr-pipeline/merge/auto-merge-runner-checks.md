# Native auto-merge: runner checks

report-outcome sets no hold label because of the issue lane's runner checks, failed or not
reported (missing or for another tip): that label would also fail `ci-status`, so pr-verify would
never run, and `ci-status` reruns those checks on the head, where a failing one goes to the fix
lanes like any other. The PR's Verification section lists each runner check's result. A `done` run
whose runner check failed opens no PR: it stops `check-failed`, which retries. A reuse leak scan is
not covered that way, so on a reused branch any scan word but `clean` still holds: `lint-repo`'s
gitleaks scan honors a `gitleaks:allow` comment or `.gitleaksignore` the branch can add, its
password rule misses short or symbol-bearing values the lane scan flags, and it reads only the
commits' patches. Every trust reason still sets the label.

A removal by a non-human cannot be lifted on that issue: both readers check every removal in the
issue's timeline, and the timeline keeps it, so a trusted person re-adding and then removing the
label still holds. The way out is a new issue a person files for the work, and a new pull request
linking it.
