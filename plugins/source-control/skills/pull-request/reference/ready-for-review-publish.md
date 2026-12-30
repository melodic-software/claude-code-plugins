# Phase 2.5: Ready for review (review, verify, flip, and report)

Companion spoke to [ready-for-review.md](ready-for-review.md) (§2.5.1 hold/`pre_ready`/`--skip` checks and §2.5.2 branch update).

**The order the skill runs follow is the fleet's pre-PR order**, owned by the pre-pr-ordering contract, bundled at [`<plugin-root>/reference/pre-pr-ordering.md`](../../../reference/pre-pr-ordering.md). Read it there; this phase cites it and never states a different one.

## Contents

- [2.5.3 Review and verify the updated head](#253-review-and-verify-the-updated-head)
- [2.5.4 Flip to ready](#254-flip-to-ready)
- [2.5.5 Post the evidence comment](#255-post-the-evidence-comment)
- [2.5.6 Hand the pull request to the change digest](#256-hand-the-pull-request-to-the-change-digest)
- [2.5.7 Report](#257-report)

## 2.5.3 Review and verify the updated head

Three runs, in the pre-PR order cited at the top of this file, plus the plan's review evidence when
a plan asks for it. Both reviews run in a fresh-context subagent, never in the authoring session:
hand it the pull request's diff
([GitHub](../../../reference/providers/github/pull-request/ready-for-review.md#read-the-diff)) and
the acceptance criteria, not the author's reasoning. Each bullet names its `pre_ready` step; skip
a step the list disabled or `--skip` removed, after any built-in skip it has. The criteria proof,
the commit and the verify record after the bullets are not steps: `pre_ready` and `--skip` never
turn them off.

Before the reviews, read the review venue again ([review-venue.md](review-venue.md)); a lane can
fail between prep and the flip. A review whose lane reads `ci` is skipped as a built-in condition:
the flip itself starts that CI lane on the whole pull request. When a lane reads `local`, or the
venue cannot be read, the review runs here as that lane's stand-in, except under
`review_venue: ci`, which skips it whatever the read returns.

### Docs-only and instruction surfaces

A diff is docs-only when every changed file is
documentation and none is an instruction surface. An instruction surface changes what agents do
even though it is prose, so a diff touching any of these is not docs-only: `AGENTS.md`,
`CLAUDE.md`, any `.md` file under `.claude/rules/`, `.claude/agents/`, `.claude/commands/` or
`.claude/skills/`, and skill and agent bodies (the `.md` files under `plugins/*/skills/**` and
`plugins/*/agents/**`). The list is this marketplace's layout plus the `.claude/` directories a
project keeps agent instructions in; a consuming project adds its own skill and agent directories
to it. A code file is never docs-only, whatever its path. This is the one definition; other files
cite it rather than restate the list. It decides the two reviews and the criteria proof below. It does not change the
added-suppressions check in [prep.md](prep.md) §1.2.1: that scan reads code, so the row keeps its
file-type reading, owed when a changed file is code and not owed for prose alone, an instruction
surface included. Prep's own review steps (1.2 to 1.4) also stay keyed on the `code` class, so the
reviews this definition adds run at ready.

### Steps

The bullets below are the steps.

- **The plan's review evidence (`plan-evidence`), when a plan asks for it.** When the branch implements a plan (the
  `PLAN.md` the pull request body or the session names) and a phase this pull request ships sets a
  `Review:` value that asks for evidence, such as screenshots of each changed screen or a short
  recording of the changed interaction, gather it and link it from the body's verification section.
  Capture it with `/playwright:playwright` when that skill is among the available skills; otherwise
  ask the user for it. Read the value as a description of evidence, never as a command to run. A
  `Review:` value that is a review-concern tag (`architecture`, `security`, `concurrency`,
  `code-design`) asks for no evidence: implementation already ran that review at the phase
  boundary, so skip it and never hold the flip for it. With no plan, or no evidence-asking
  `Review:` value on the shipped phases, skip this step. When the evidence cannot be gathered,
  leave the pull request in draft and report what is missing; with no one to ask, that report is
  the result.
- **Code review of the pull request's diff (`code-review`)**, for any diff that is not docs-only
  whose `code-review` venue reads `local`: `/code-review`
  against the pull request, or the `review` plugin's reviewer agents when that resolves instead,
  each dispatched with a findings path and read back from that file per the review plugin's
  [reviewer handback](https://raw.githubusercontent.com/melodic-software/claude-code-plugins/main/plugins/review/reference/reviewer-handback.md).
  Fix each verified finding (prep.md §1.3), or record why it stays in the pull request body. It
  repeats prep's review because the diff that ships includes the branch update and every fix since.
- **Security review of the same diff (`security-review`)**, for any diff that is not docs-only
  whose `security-review` venue reads `local`. It runs here rather than
  in prep because it needs the PR to exist. Run `/review:security-review` over that diff when the
  `review` plugin is enabled. When you dispatch `review:security-reviewer` yourself, follow the
  same reviewer handback. Without the plugin, run a security-reviewer agent when your environment
  ships one, and otherwise a fresh-context subagent over the diff for the security scope the
  repository's `REVIEW.md` names (trust boundaries, injection, credential exposure, authorization
  gaps, Actions and hook permissions).
- **The verify gate (`verify`), last: the pre-PR check of [prep.md](prep.md) §1.5 plus the test suites below.** The update moved HEAD, so the check that ran
  in prep no longer covers the commit that ships. It runs after the commit below; nothing that
  edits the tree runs after the gate. Its last part is deterministic: `scripts/check-affected.sh
  --tests` when the repository ships it, otherwise the commands §1.5 resolves plus the test
  suites the repository's CI workflows name for the ecosystems the branch touches. That part
  runs inside the record command below, so the result comes from its exit status. When CI's test
  lanes already passed on the head, the suites are skipped as a built-in condition (**CI's test
  lanes**, below); `ready --verify-local` runs them anyway.

**Criteria proof (advisory).** When the pull request body has an `## Acceptance criteria` section
and the diff is not docs-only, run `/verification:confirm` (if enabled) on the PR worktree's HEAD
after the commit below and before the **CI's test lanes** read and the gate, so each criterion's
row names the test or check that proves it. For a row whose test-or-check cell reads `none ran`,
add the test, commit it and run confirm again on the new head, or name the criterion in the 2.5.7
report with why it cannot be tested. It never holds the flip.
A criterion marked `(not in this PR)` needs no test here; name it in the 2.5.7 report.

**Commit, then record the verify result.** Both run in every repository and every run, whatever
`pre_ready` or `--skip` says. First commit whatever the reviews changed, so the gate and the record
cover the head 2.5.4 flips. Then record one result for the PR worktree's HEAD. 2.5.4 reads it:
prose cannot stop the flip, a script in the flip's own shell command can.

**The PR worktree** is the checkout that has the PR's head branch checked out, which need not be
the one the shell sits in: a session in the main checkout can run `ready <pr>` for a PR built in
another worktree. `scripts/pr-worktree.sh --pr "$PR_NUMBER" --dir "<checkout>"` prints its path:
the worktree `git worktree list` shows on the PR's head branch, whose HEAD contains the PR's head
commit. `<checkout>` is the path of the checkout of the PR's repository the session works on
(absolute, or `.` when the shell sits in it), so the script never depends on the shell's directory. A
`<checkout>` inside the PR's worktree gets that worktree's top level back, so the
gate runs as it would from there. Each `verify-gate.sh` call names `--dir "$PR_TREE"` for the same
reason. When no worktree has the head branch checked out, or the one that has it lacks the head
commit (another branch of that name, such as a fork's `main` beside this repository's), the script
exits 2 and each record command below records nothing, so 2.5.4 refuses the flip: check the PR out
with the forge's PR checkout and run the gate again.

**CI's test lanes.** After the commit and before the gate, read the venue's `tests` line for the
PR worktree's HEAD ([review-venue.md](review-venue.md)), unless the run was invoked as
`ready --verify-local` or `review_venue` resolved to `local`, either of which runs the gate in
full. `$REPO` is the repository 2.5.1 resolved:

```bash
PR_TREE=$(bash "<skill-dir>/scripts/pr-worktree.sh" --pr "$PR_NUMBER" --dir "<checkout>") || exit 1; bash "<skill-dir>/scripts/review-venue.sh" --head "$(git -C "$PR_TREE" rev-parse HEAD)" --repo "$REPO"
```

When it reads `tests ci healthy`, CI already ran the test suites on the commit 2.5.4 flips. Skip
the suites only: the gate's deterministic last part still runs, as `scripts/check-affected.sh`
without `--tests` (still running the repository's other affected checks), or the commands §1.5
resolves when the repository does not ship it.
Record its result with the first
command below. Report the verify line as that result, with the suites `skipped (CI covers it)`
and the venue line's detail, naming the suites skipped: the list `scripts/affected-tests.sh`
prints with no arguments, run from `$PR_TREE`, when the repository ships it, otherwise the
test-lane names the venue line gives. When the line reads `local`, the venue cannot be read, or
the run passed `--verify-local`, the gate runs in full as below. A head pushed while the PR is a
draft reads `local`: a draft skips the test lanes, so its first flip runs the suites here up to the
budget and leaves the rest to CI. A PR moved back to draft keeps the results of a head pushed while
it was ready. `ci-status` gates the merge either way.

- `verify` ran: after the rest of §1.5, run its deterministic last part through
  `verify-gate.sh run`, which runs the command and records the result itself, so no result is
  typed by hand. It runs the command from the PR worktree's top level, so the tree checked never
  depends on the shell's directory, and the record names that tree's HEAD. A pass records `pass`.
  When the PR worktree ships `scripts/check-affected.sh`:

  ```bash
  PR_TREE=$(bash "<skill-dir>/scripts/pr-worktree.sh" --pr "$PR_NUMBER" --dir "<checkout>") || exit 1; bash "<skill-dir>/scripts/verify-gate.sh" run --dir "$PR_TREE" --head "$(git -C "$PR_TREE" rev-parse HEAD)" -- bash scripts/check-affected.sh --tests
  ```

  It takes no `--base`, so a failure records `fail` without a run on the base: the script checks
  only the files changed since the merge-base, so on the base commit it has nothing to check, and
  it exits 2 when the base ref has moved past that commit (`scripts/check-affected.sh`, the "no
  changed files" exit).
  When the venue's `tests` line read `ci` (above), drop `--tests` from the command, so the suites
  CI already ran are the only part skipped.

  Without `scripts/check-affected.sh`, run the commands §1.5 resolves, with the test suites added
  unless the line read `ci`, as steps of the runner below: each `step <name> <command>` runs
  whatever the earlier steps did and prints `FAIL <name> (exit N)` for a step that fails, so every
  step runs on the head and on the base and a step's failure is named. A step name has no spaces.
  Give no step a fail-fast flag (`set -e`, `pytest -x`, `jest --bail`): a run that stops at its
  first failure never prints the later ones, so a new failure behind a shared one is not compared.
  A step killed by a signal (`FAIL <name> (exit N)`, N of 128 and above) records `fail`.
  `$BASE` is the PR's base branch and `$REMOTE` the remote `resolve-remote.sh --dir "$PR_TREE"`
  prints, as [Decide and carry out the update](ready-for-review.md#decide-and-carry-out-the-update) step 2 reads
  them, read again when `base-merge` did not run:

  ```bash
  PR_TREE=$(bash "<skill-dir>/scripts/pr-worktree.sh" --pr "$PR_NUMBER" --dir "<checkout>") || exit 1; bash "<skill-dir>/scripts/verify-gate.sh" run --dir "$PR_TREE" --head "$(git -C "$PR_TREE" rev-parse HEAD)" --base "$REMOTE/$BASE" -- bash -c 'rc=0; step() { n=$1; shift; "$@" || { r=$?; echo "FAIL $n (exit $r)"; rc=1; }; }; step <name> <command>; step <name> <command>; exit $rc'
  ```

  Name paths in the steps relative to the tree: `run` refuses a command with an argument that
  contains the PR worktree's path, since the base run would check the head again.

  With `--base`, a failure is run again, by the same command, in a throwaway worktree at the
  merge-base of the head and `$REMOTE/$BASE`, and records `base-fail` only when both runs exit
  with the same status and fail the same tests: the failure predates the pull request. The tests
  are compared by name, as the sorted list of every failing test name, duplicates included. Only
  these output forms are read: TAP `not ok` (not `# TODO` or `# SKIP`; one with no description is
  `<unnamed>`), pytest `FAILED` and `ERROR`, go `--- FAIL:`, Pester `[-]`, dotnet `Failed`, the <!-- portability-ok: dotnet names a runner output form the gate reads, not a stack default -->
  spec reporters' cross marks, `FAIL: [n] name`, and the runner's `FAIL <name> (exit N)`, which
  is compared with its exit, so a step that crashed differs from one that failed. A
  failure printed in any other form is not compared, so a new failure in another form beside a
  shared named one is not caught. Two runs that fail the same test for different reasons also
  match: the comparison is by name only, so the record keeps each test's first detail (the text
  after ` - ` or ` — `, after a pytest parameter id's `]`) from both runs and the `base-fail` line
  shows both. An exit of 128 and above records `fail` in either case, since a command killed by a
  signal can stop before the failures that matter. When neither run names a failing test, the two
  logs must be the same once color codes, the two tree paths, 40-hex shas and `<n>ms` or `<n>s`
  durations are normalized, and an exit of 2, 126 or 127 (the command could not run) or a head
  log with nothing in it records `fail`. An exit of 2 with named failures, such as a pytest
  collection error already on the base, is compared by name. A failing test only one run has, a different
  exit status, a base that passes, or a base that cannot be checked out records `fail`, and the
  command's stderr names why; a base worktree without the head's setup can fail everything, which
  records `fail`. `base-fail` does not stop the flip; its one line, naming the base commit and the
  failing tests, goes in the 2.5.7 report.

  When an earlier part of §1.5 already failed, record `fail` directly, with the `skip verify`
  bullet's command and `--result fail`. A recorded `fail` stops the flip.
- `verify` did not run because the `read-pre-ready.sh` output has a `verify disabled` line:
  record with `--from-pre-ready`, which reads `pre_ready` at the base itself and records
  `skipped` only when the base is the base repository's default branch and its list turns
  `verify` off. Any other read records nothing and exits 4: run the gate as in the bullet above.
  `$BASE_REPO` and `$BASE` are the base repository and branch the pre-ready read used
  ([GitHub](../../../reference/providers/github/pull-request/ready-for-review.md#read-the-pre-ready-steps-at-the-base)):

  ```bash
  PR_TREE=$(bash "<skill-dir>/scripts/pr-worktree.sh" --pr "$PR_NUMBER" --dir "<checkout>") || exit 1; bash "<skill-dir>/scripts/verify-gate.sh" record --from-pre-ready --repo "$BASE_REPO" --base "$BASE" --dir "$PR_TREE" --head "$(git -C "$PR_TREE" rev-parse HEAD)"
  ```

- `verify` did not run because the `parse-ready-skip.sh` output has a `skip verify` line (a
  present person's `--skip`): record `skipped` with the command below. Neither bullet applies when
  the venue's `tests` line reads `ci`, which skips only the suites (above). The report still names
  the skip or the disabling (2.5.7).

  ```bash
  PR_TREE=$(bash "<skill-dir>/scripts/pr-worktree.sh" --pr "$PR_NUMBER" --dir "<checkout>") || exit 1; bash "<skill-dir>/scripts/verify-gate.sh" record --dir "$PR_TREE" --head "$(git -C "$PR_TREE" rev-parse HEAD)" --result skipped   # or --result fail
  ```

Completion criterion, for each step that ran: any review evidence the plan asks for is linked,
the findings of each review that ran are fixed or recorded, and the verify gate is clean on the
PR worktree's HEAD. In every run, a result is recorded for the PR worktree's HEAD: `pass`,
`base-fail` or `fail` from `verify-gate.sh run`, or `skipped`.

## 2.5.4 Flip to ready

When 2.5.3 committed anything, push it all in one push, then wait for the push's run (below)
before flipping: that run is created seconds later with a payload that still says draft, and
through the per-PR concurrency group it cancels a ready run that started first. The
cancelled run leaves `ci-status` red, and the draft run skips every lane. Push through
`push-branch.sh`, as [create-body-and-gate.md](create-body-and-gate.md) does: it pushes to the remote `resolve-remote.sh
--push` resolves, so a fork or triangular checkout never pushes to the wrong remote. `--pr` pushes
the pull request's head branch even when the session runs in another worktree, and exits non-zero
when that branch has no local ref or a push URL of its push remote is not the PR's head repository
on github.com (an SSH host alias or an enterprise host refuses). Inside a lane
(the acting gh login is a GitHub App `[bot]` login), it hands the push to the plugin's
`lane-push.sh` instead, as the `merge.agent-identity` the repository configures, and refuses when
the session does not act as it, or when `--pr` names a fork head and no `--dir <checkout>` names
the checkout to push (loop-lane convention, "Lane write identity"). For a fork head in a lane, add
`--dir` with the PR's checkout. With `sync_stale_base` on, a base that moved on overlapping paths
since 2.5.2 is merged in before the push (see [create-body-and-gate.md](create-body-and-gate.md) §2.4.1, exit 4 on a
conflict), and its stderr names the new HEAD. That merge commit is not the head the verify gate
recorded, so the head wait below can time out and the flip refuses, leaving a draft; run `ready`
again.

```bash
bash "<skill-dir>/scripts/push-branch.sh" --pr "$PR_NUMBER" || exit 1   # only when 2.5.3 committed anything
```

The [sequence's rule for a later push](ready-for-review.md#decide-and-carry-out-the-update) applies here.

**Wait for the push's CI run.** When the PR was already out of draft at 2.5.1, skip the wait. Take
the head commit from the PR worktree's HEAD (2.5.3), the commit the verify gate recorded, and wait
up to 60 seconds for the PR's head on the forge to equal it. When it is not the `HEAD_BEFORE`
recorded in 2.5.2 (the base merge, a rebase, the forge's update or a push of local commits moved it), wait up
to 90 seconds, reading every 10, for CI runs to exist for the new head commit and their count to
hold steady across two reads.
The wait counts the head's runs from every workflow, so it needs no CI workflow name
([GitHub](../../../reference/providers/github/pull-request/ready-for-review.md#wait-for-the-pushs-ci-run)).
Then flip whether or not one appeared; a timeout is reported, and the backstop below covers it.
When nothing was pushed, skip the wait and flip as before.

Then run the hold check of 2.5.1 again
([GitHub](../../../reference/providers/github/pull-request/ready-for-review.md#check-for-a-hold)),
since a hold can land during the reviews; on any exit but 0, leave the PR in draft, report the
check's output, and stop.

**Closing claims.** Then, in every run and on the head that will flip, check each issue the PR
would close against that head's diff the way [create.md](create.md) §2.4.0 does ("Close only what
the diff finishes"). Take the issues from the forge's own list of the PR's closing references, not
from the linkage line alone, and read each in its own repository
([GitHub](../../../reference/providers/github/pull-request/ready-for-review.md#read-the-closing-claims)).
An earlier pull request's credit counts only when that pull request is on the body's own
`Siblings:` line and its body says it delivered the item, as pr-verify credits it (pr-pipeline
convention, section "Verifier verdict"). A closing reference whose read fails or comes back empty
counts as not delivered, never as a pass. This is not a `pre_ready` step: neither the list nor
`--skip` turns it off. When an issue has an item not delivered, leave the PR in draft and report,
per issue, the `Refs: #N` line and the `## Remaining` items the body needs (or the failed read),
the way [create-body-and-gate.md](create-body-and-gate.md) §2.4.1 writes them; the body is the author's to change, and `ready` runs again
after it changes. The flip's own shell command also checks that the forge's head for the
PR is that local head, then runs `verify-gate.sh check` for it, and goes on only on exit 0: a head
the forge never matched or that moved since, a `fail`, or no result recorded for that head (a
commit after the record voids it) refuses the flip and the PR stays a draft. A `base-fail` exits 0
and prints its one line, which the 2.5.7 report carries. Otherwise, when
`--skip` removed a step, post the skip comment (see "Skip a step for this run"), then mark the PR
ready
([GitHub](../../../reference/providers/github/pull-request/ready-for-review.md#flip-to-ready)).

**Confirm a ready run, toggle once if missing.** After the flip, wait up to 120 seconds, reading
every 10, for a CI run on the head that did not exist before the flip
([GitHub](../../../reference/providers/github/pull-request/ready-for-review.md#confirm-a-ready-run)).
When none appears, switch the PR back to draft and mark it ready again, once, then wait the same
way. A rerun does not help: it replays the draft payload; limit the draft toggle to one attempt. When the
toggle fails or the second wait also finds none, read the draft flag again, report both, and stop;
a PR left in draft by a failed re-ready is a failure to name, not to retry. Skip this confirmation
when the PR was already out of draft at 2.5.1, and whenever the flip refused: the confirmation and
the toggle run only after a flip that exited 0, since the toggle's re-ready has no guard of its own.

In a cloud session the CLI flip fails, because the flip is a GraphQL mutation. Two routes work
there: the proxy's REST route, or the GitHub MCP `update_pull_request` call with `draft: false`
([GitHub](../../../reference/providers/github/pull-request/ready-for-review.md#flip-to-ready)).

Completion criterion: the PR's draft flag reads `false`
([GitHub](../../../reference/providers/github/pull-request/ready-for-review.md#read-the-draft-flag)),
and, when this run flipped it, a CI run created after the flip exists for the head.

## 2.5.5 Post the evidence comment

Step `evidence`. It runs after the flip, so nothing it finds can hold the PR in draft, and for a PR
already out of draft at 2.5.1 it runs after 2.5.3. A PR this run left in draft skips it. An
unattended run also skips it as a built-in condition ([evidence.md](evidence.md)). Each check below that fails posts nothing,
and the report names which one failed:

1. **A verify result that lets the flip through.** The flip reads the same record, so
   `verify-gate.sh check` for the PR worktree's HEAD must exit 0:

   ```bash
   PR_TREE=$(bash "<skill-dir>/scripts/pr-worktree.sh" --pr "$PR_NUMBER" --dir "<checkout>") || exit 1; bash "<skill-dir>/scripts/verify-gate.sh" check --head "$(git -C "$PR_TREE" rev-parse HEAD)" --dir "$PR_TREE"
   ```

   A `fail`, or no result for that head, is reported as the verify result.
2. **An evidence file for this head.** This is the file passed as `ready [<pr>] --evidence <file>`.
   Without that flag, it is the `e2e-summary.json` of a `/testing:run-e2e --unattended` run, or the
   `report.json` of one `/app-control:drive` run, that this session made on the PR worktree's HEAD
   after its last commit. A run on another head or on uncommitted changes does not count. With no
   file, report `no evidence file for head <sha>`. A docs-only change usually has none.
3. **A confirmed verdict.** Print the verdict for that head:

   ```bash
   PR_TREE=$(bash "<skill-dir>/scripts/pr-worktree.sh" --pr "$PR_NUMBER" --dir "<checkout>") || exit 1; bash "<skill-dir>/scripts/confirm-verdict.sh" show --head "$(git -C "$PR_TREE" rev-parse HEAD)" --dir "$PR_TREE"
   ```

   Go on only when it prints `confirm: CONFIRMED for head <sha>`. Any other output, such as
   `NEEDS WORK` or no verdict recorded, goes into the report as printed.
4. **The forge shows that head.** The PR's head commit on the forge must equal the PR worktree's
   HEAD. A commit from 2.5.3 that was never pushed leaves the two different.
5. **Post.** Run the [`evidence` action](evidence.md) as
   `evidence <pr> --evidence <file>`, with `PR_NUMBER` passed explicitly. That action keeps its
   own gates: it re-reads the verdict, attaches only publishable captures, posts nothing on a
   leak-scan hit, and keeps one comment per PR, edited in place for a new head.

A refusal by the `evidence` action never moves the PR back to draft. The report names the step
that refused and why. Any other comment this account has on the PR, such as 2.5.4's skip comment,
a rebase's range-diff or a `delegate` request, makes the `evidence` action refuse under its
one-comment-per-identity check, unless the post goes through the separate account that check
names.

## 2.5.6 Hand the pull request to the change digest

After the flip, so the digest reads the head the push just published: when `/review:explain-change`
resolves in this session, invoke it on the pull request with `--event ready`, naming the blast
radius when a plan or `/review:quality-gate downstream` assessed one. Pass neither `--requested`
nor `--policy`: the flip is not a request for the digest, so the resolved `digest_policy` decides,
per the
[review-digest convention](https://raw.githubusercontent.com/melodic-software/claude-code-plugins/main/lib/references/review-digest.md):
`off` does nothing, `offer` offers the digest when a trigger fires, and `always` builds it.

Before the hand-off, run `python3 "<skill-dir>/scripts/media.py" stale "$PR_NUMBER" --repo <owner>/<repo>`,
so a reviewer-media section that shows a commit older than the head this phase published says so
([media.md](media.md), "Stale media"). It does nothing on a body with no such section, and a
failure is reported, never a reason to undo the flip.

The digest gates nothing: no step of this phase or of [readiness.md](readiness.md) reads it. A
skip, an unanswered offer, or a skill that does not resolve all go on to 2.5.7; a reader who
accepts the offer later gets the digest then.

Last, on the confirmed head: when `/review:reviewer-media` resolves in this session, invoke it on
the pull request with `--handoff` and the same blast radius. Its
[reviewer-media convention](https://github.com/melodic-software/claude-code-plugins/blob/main/lib/references/reviewer-media.md)
decides whether media are built, and the request label counts. Like the digest it gates nothing:
its outcome is one report line, and a failure never undoes the flip.

## 2.5.7 Report

Report one line per step, in the order they ran, each with exactly one outcome:

- **ran, passed** or **ran, failed**, with the detail the step owes: the update's `method`, `rule`
  and result (and any fallback or `hold`), the review evidence's link or what is missing, each review's findings and how each was dispositioned
  (or the fallback that stood in for the review), and for a review, that it ran in place of its CI
  lane and the venue line that sent it here; the verify gate's result with the head it ran on, and
  when CI's test lanes covered the suites, `skipped (CI covers it)` naming the skipped suites;
- **ran, failed on the base too**, for a `verify` that recorded `base-fail`, with the
  `verify: base-fail ...` line `verify-gate.sh` printed, which names the base commit, the failing
  tests and whether it compared test names or exit status;
- **skipped**, naming the built-in condition (a docs-only diff, the CI lane covers it with the
  venue line's detail, no plan or no evidence-asking `Review:` value, already out of draft for the
  flip, an unattended run for `evidence`);
- **not posted**, for `evidence`: the 2.5.5 check that failed, with what it printed, or the
  `evidence` action's refusal and the step that refused;
- **skipped by `<login>` for this run: `<reason>`**, for a step `--skip` removed;
- **disabled by `pre_ready` at `<base-branch>`**, for a step the list turned off. A disabled or skipped step
  is never reported as passing.

The lines are the hold check, `base-merge`, `plan-evidence`, `code-review`, `security-review`,
`verify`, the push, the CI-run wait (found, or timed out), the hold re-check, the closing-claims
check (each closed issue delivered, or the issues held back with their undelivered items), the
flip, the ready-run confirmation (found, or toggled draft and ready once with its outcome),
`evidence` (the comment URL and whether it was created, edited or reposted, or the check or
`evidence` step that stopped it), the digest (skipped, offered, built, or not
available), the confirm verdict, and the measure verdict when one is recorded. Above them, one line for where the step list came from: the
reader's `source`, and for `fail-closed` its reason. Then choose who watches the PR from here, per
[watch-handoff.md](watch-handoff.md).

The confirm verdict line is the `/verification:confirm` verdict recorded for the PR worktree's
HEAD, the head 2.5.4 flipped. The measure verdict line is the `/verification:measure` verdict
recorded for that head on the improvement claim it judged, `CANNOT QUANTIFY` when no baseline was
captured before the change; a head with no measure verdict prints no measure line. Print both with
the command below and report its output as written: the confirm verdict (`CONFIRMED`, `NEEDS WORK`
or `NOT VERIFIED`) with each `MISSING` or `PARTIAL` item and each criterion the criteria proof
(2.5.3) left at `none ran`, with why it cannot be tested, or that no verdict is recorded
for this head, then any measure verdict with its `CLAIM`. A verdict recorded for an earlier head does not
count. Both lines are advisory: read after the flip, no verdict, present or missing, ever holds the
PR in draft, and the `verify` gate's record for the head is a separate file this command never
reads or writes.

```bash
PR_TREE=$(bash "<skill-dir>/scripts/pr-worktree.sh" --pr "$PR_NUMBER" --dir "<checkout>") || exit 1; PR_HEAD=$(git -C "$PR_TREE" rev-parse HEAD) || exit 1; bash "<skill-dir>/scripts/confirm-verdict.sh" show --head "$PR_HEAD" --dir "$PR_TREE"; bash "<skill-dir>/scripts/confirm-verdict.sh" show --of measure --head "$PR_HEAD" --dir "$PR_TREE"
```
