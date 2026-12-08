# /source-control:pull-request Checklist

Copy into your project's working-notes location (or track inline). Tick each box as its action completes.

## Lifecycle

- [ ] Phase 0: Parse action + detect state. Live PR lookup, branch check, route to the phase
- [ ] Phase 1: Prep. Classify the diff; run each class's skills (agents/inline fallback when a plugin is not enabled); verify findings; simplify; comment pass; run the project's build+test+lint gate
- [ ] Phase 2: Create. Branch-name conformance check; push through `scripts/push-branch.sh`; open the PR with `Closes #N` if the branch carries an issue number, as a draft that Phase 2.5 flips unless the open state is `draft`
- [ ] Phase 2.5: Ready. Update the branch from its base; code and security reviews over the PR diff; verify gate on the updated head; mark the PR ready
- [ ] Phase 3: Monitor. Push channel (when available) or Monitor watch fallback; CI watch + comment response loop; research before any fix
- [ ] Phase 3.5: Comments. Evaluate/respond to PR comments only (sub-phase of monitor)
- [ ] Phase 4: Merge. Squash-merge deleting the head branch in a regular checkout, or squash-merge without deleting it plus, once the PR is `MERGED`, `git push "$REMOTE" --delete --end-of-options '<branch>'` in a linked worktree, only for a head branch that passes the name rule in `reference/merge.md` 4.2; worktree transition (reuse it, or release this session's lock), never removal, which is `/source-control:worktree cleanup`; verify

## Skip criteria

- Phase 1 sub-steps may use `prep quick` / `prep review-only` / `prep simplify-only` variants for partial coverage
- Phase 2.5 skipped only when the PR is already out of draft and every step `reference/ready-for-review.md` runs for it (branch update, each review its venue, `pre_ready`, `--skip` and the docs-only rule leave on, verify gate) has run clean on the current HEAD
- Phase 3.5 skipped when no review comments arrived
- Phase 4 never skipped (merge + worktree transition non-negotiable)

## Non-negotiable gates

1. Finding verification before user presentation (Phase 1)
2. Research-gated CI fixes (Phase 3). No fix without researched multi-source consensus

## How to use

Copy + tick + survive `/clear`.
