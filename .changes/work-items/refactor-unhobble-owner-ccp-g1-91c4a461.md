---
bump: minor
---

### Changed

- **The pipeline shape sets a goal instead of a fixed lane sequence.** `reference/pipeline-shape.md` requires a tested change that passes one completion check against the item's done-when; the worker chooses which of Explore, Research, Plan and Devil's advocate an item needs. Order stays fixed only for claim before work and Implement and Test before the completion check.
- **One completion check replaces the separate Review and Verify lanes.** A single fresh-context check of the finished change, by an agent that did not write it, runs before the PR; the post-green PR review pass is unchanged. The three fixed implementer, reviewer and verifier roles are gone: the worker splits context as the item needs, with a separate earlier reviewer suggested for high-blast-radius or security-surface diffs.
- **`work` Step 5 makes subagent dispatch optional.** Implementation still happens only in an isolated out-of-tree worktree pushed through `lane-push.sh`, never in the default-branch checkout, but the orchestrator may implement directly or dispatch a scope-fenced subagent when the item splits into independent pieces or needs a fresh context. Direct implementation edits only through absolute paths under that worktree. A new pre-PR Completion check sub-step has a fresh-context agent that did not write the change check the diff against the item's done-when.
- The work-loop and attend-queue rate-limit floor's account-switch bullet states the `.oauthAccount.emailAddress` read without the `MUST` booster, re-inlined from `rate-limits`' reader contract.

### Removed

- **The bug path's reproduction capture check.** The two reproduction runs, judged against broken and expected states named in advance, settle reproduction; the before-and-after proof is still checked at PR time. The `evidence_reviewed` fix-gate floor goes with it, so the fix gate has six conditions and four floors.

### Deprecated

- `bug_path.fix_gate.evidence_reviewed`, `verification` and `verification_skills` in `docs/conventions/work-items.yaml` have no effect; the schema still accepts them so an existing file loads, and the fix gate names a set one as ignored. The plugin's copy of `lib/read-verification.sh` is removed.
