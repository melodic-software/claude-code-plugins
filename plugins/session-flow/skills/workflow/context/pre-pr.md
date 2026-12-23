# Pre-PR Sequence

Ordered checklist for code changes heading to a pull request. Complete in order; each step gates the
next. Use the consuming repo's own commands and review criteria at each gate.

The **order** below is owned by the marketplace's `pre-pr-ordering` convention, not by this file.
More than one plugin routes into this sequence, so the order lives where every routing surface can
cite the same one. This file owns what each step *does*. When this repo's
`docs/contracts/pre-pr-ordering/README.md` is available, it is the authority on the ordering and
on why outcome verification sits after the simplify pass.

1. **Test thoroughly.** Run all affected tests, smoke test new functionality, verify edge cases.
   No PR without evidence the changes work
2. **Review.** Self-review the full diff (`git diff HEAD` catches staged + unstaged) against the
   repo's conventions; that is the floor. The `verification` level decides whether a
   fresh-context reviewer also runs here; if this session has not resolved it yet, resolve it
   first, as `workflow/SKILL.md` ("The verification level") says. Only `strict` dispatches one,
   which never sees your rationale, and the step is then done only when it has returned and its
   blocking findings are resolved. Under `standard` the self-review closes the step, and the one
   fresh-context check runs at step 7 on the final diff. Under `light` and `off` the self-review
   closes the step and the report notes `verification: skipped (<level>)`
3. **Stage surgically.** `git add <path>` for specific files, never `git add -A` or `git add .`
   (risk of including secrets, build artifacts, or unrelated changes)
4. **Simplify.** Pass over the changed code for reuse, clarity, and unnecessary complexity, then
   run the comment pass over the branch's changed code files
   (`/code-tidying:remove-comments --pipeline --base <remote>/<base-branch>` when that plugin is enabled;
   without that plugin, report `comment pass not run: code-tidying plugin not enabled`), in
   `report` mode when unattended unless the project pre-approves comment edits there
5. **Review the simplify diff.** Inspect what changed; approve or revert each edit individually
6. **Re-test after simplify.** Cleanup edits can introduce issues; run the tests again
7. **Verify outcome.** One fresh-context completion check on the final diff, after step 6: it
   reviews the diff for defects and confirms the result matches the Brief with evidence (see
   `steps.md` stage 11). At `standard` it is the only fresh-context dispatch in this sequence;
   `strict` runs it as well as step 2's reviewer; `light` and `off` skip it with the skip token.
   Never claim improvement without measurements
8. **Open the PR**, only after steps 1–7 pass

## Reviewing incoming findings (CI + bot review)

- **Research before fixing CI failures.** Diagnose the root cause from logs; never guess-fix and
  re-push in a loop
- **Evaluate review comments before acting.** Verify each claim against the code; classify
  VALID / INCORRECT / UNCERTAIN with evidence, and fix only the valid ones

## Scope tips

- Docs/config-only changes may skip steps 4–6 when there is no code to simplify
- A prose or comment edit that changes no behavior skips step 7's separate check, except under
  `strict`, which still runs step 7; the step 2 self-review still confirms nothing else changed
  (`context/philosophy.md`). Skill, instruction and agent prose (`SKILL.md`, `context/`,
  `reference/`, rules, `CLAUDE.md`, `AGENTS.md`) is behavior and never takes this exemption
- Keep the PR small and cohesive. Split unrelated changes into separate PRs
- **Override boundary.** This sequence, its steps and their order, including the simplify pass
  (4–6), is not consumer config; the plugin exposes no setting that reorders it or swaps in a
  different checklist. The order is **fleet identity rather than this plugin's identity**: it is
  owned by the `pre-pr-ordering` convention, which binds every plugin that routes into this
  sequence, so a sibling plugin prescribing a different order at a handoff is a defect against that
  convention rather than a permitted local variation. The fixed part is the skeleton, not the gates: a
  consumer's own commands, review criteria, and any mandatory gates (e.g. security review or
  approval) are still honored, applied at the matching step (the intro above) and independently
  enforced by the consumer's own CI and branch protection, which this advisory map never overrides.
  What is not configurable is the sequence structure itself. A consumer whose required ordering
  genuinely differs runs that structure as its own documented workflow, separately from this skill.
