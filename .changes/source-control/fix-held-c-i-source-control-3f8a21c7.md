---
bump: patch
---

### Fixed

- **`pull-request create --pushed` still runs the base update.** The action table said the mode
  skips the update; it skips stage, commit and branch push but runs the §2.4.1 base update when it
  applies, as `create.md` §2.7 says.
- **`babysit-prs` review fixes commit through `/source-control:commit`.** The loop checklist gave a
  plain `git commit -m "<type>: <description>"`, bypassing the resolved subject convention and
  trailer.
- **The lane-pin and merge-lane passages no longer describe a work-class check.** `safety.md` and
  `babysit-loop`'s `escalation.md` said the partition admitted C2-C4 or C1-C4 PRs; the partition
  compares no work class, and the only class it still holds is C5 (untrusted provenance). The
  `babysit-loop` evals that asserted a work-class eligibility test now match.
- **`setup` describes tracker keys in `branch_issue_pattern`.** `apply-convention.md` said
  `parse-branch-issue.sh` prints only an all-digit capture; it also prints a tracker key such as
  `SW2-1234`.
