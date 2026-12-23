# Block merges until the AI review of the head commit passes

`CI Status` fails on a ready pull request, and in the merge queue, unless the shared AI review pipeline has passed the head commit. The maintainer made the review the gate so that it decides which pull requests need a person and the rest merge unattended. The verdict is read inside `CI Status` and is not a required check of its own, because [GitHub reports a skipped job as passing](https://docs.github.com/en/pull-requests/how-tos/merge-and-close-pull-requests/troubleshooting-required-status-checks): a review run that never started would open the gate.

## Considered options

- **Advisory reviews that earn blocking status by measured precision:** the starting position, dropped when reviews became the gate.
- **Reviews in the maintainer's own session, proved by a block in the pull request body:** used for five days. The proof was self-reported and easy to forge, and pull requests opened any other way got no review.
- **One review per pull request instead of one per push:** 14 of 40 merged pull requests had no successful review, because GitHub does not start `pull_request` workflows while a pull request conflicts with its base.
- **Skip reviews for a list of bot logins:** a changed upstream default added two bots that nobody had decided to exempt.

## Consequences

- A model outage, an expired credential or the lane-wide off switch blocks merges until a review passes or an organization owner bypasses the rule.
- A usage or credit limit does not block: the review is marked skipped and the merge goes ahead. Only a security-sensitive change whose security review hit the limit is held. Turning off one review or provider also lets merges through without it.
- Three kinds of bot pull request are exempt from the gate: releases, standards syncs, whose content was reviewed at its source, and Dependabot updates the policy rates low risk. Each is matched on account, branch, signed commits and changed files, so a login alone never earns it.
- A low-risk docs-only change skips the security review, and a later docs-only push can reuse an earlier clean security pass.
