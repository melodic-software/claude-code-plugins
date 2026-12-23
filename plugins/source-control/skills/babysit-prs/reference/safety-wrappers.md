# Safety Rules: Guarded Mutation Wrappers

## Contents

- [Guarded Mutation Wrappers](#guarded-mutation-wrappers)

Companion to [safety.md](safety.md) (boundaries, checkout/push invariants, gates, review-settle hold). See also [safety-merge-lanes.md](safety-merge-lanes.md) (async merge, merge lane, autopilot tier) and [safety-unattended.md](safety-unattended.md) (unattended merge, harness permissions, never-auto/comment policy).

## Guarded Mutation Wrappers

The two guarded mutations run **only through their wrapper scripts**,
`source-control-babysit-merge` and `source-control-babysit-resolve-thread`, never through the
raw Python behind them (`python … babysit_merge.py`), which would bypass the wrapper's own guards
(such as the merge wrapper's `--allow-unpinned-head` rejection). The wrappers are this skill's own
deterministic authorization layer: they encode exactly what worker and autopilot are allowed to do.

Invoke each wrapper **by its bundled path**, the same form the read-only sibling scripts under
`<plugin-root>/scripts/` use:

```text
bash "<plugin-root>/scripts/source-control-babysit-merge" <args>
bash "<plugin-root>/scripts/source-control-babysit-resolve-thread" <args>
```

Launching the wrapper by path still runs the wrapper itself, so every wrapper guard stays intact.
It is not a guard-dodging re-spelling (only invoking the raw Python is).

Two facts decide the invocation form:

- **The wrappers have no bare name.** A plugin's top-level `bin/` is the only way to put one on
  the Bash tool's `PATH`, and the plugin keeps none: its presence blocks claude.ai organization
  plugin sync (#5850), and its delivery is unreliable, since a plugin's `bin/` reaches `PATH` only
  through the session shell snapshot's final `export PATH=` line
  ([anthropics/claude-code#68066](https://github.com/anthropics/claude-code/issues/68066)).
- **The path form cannot match a bare-name allow rule.** Before matching Bash rules Claude Code
  strips only a fixed wrapper set, read at
  [permissions](https://code.claude.com/docs/en/permissions#process-wrappers).
  `bash` is not among them (as of 2026-11-04; recheck per the verification record below), so `bash "…/scripts/source-control-babysit-merge" …` matches as a `bash`
  command and never satisfies a pre-approved `Bash(source-control-babysit-merge:*)`. That rule does
  not cover these invocations, and cannot while the wrappers have no bare name, so **what happens next is the permission mode's call, not the allow rule's.** Six modes
  exist, named by the config values hooks and settings use: `default`, `acceptEdits`, `plan`,
  `auto`, `dontAsk`, and `bypassPermissions`. `default` is the mode the CLI, `claude --help`, the
  VS Code and JetBrains extensions, and the desktop app display as **Manual**, and from v2.1.200 the
  CLI also accepts `manual` as an alias wherever the value is typed
  ([permission modes](https://code.claude.com/docs/en/permission-modes#available-modes)). An
  uncovered wrapper call lands three ways:
  - **`default` and `acceptEdits` prompt.** `acceptEdits` auto-approves file edits and a built-in
    set of filesystem commands that `bash` is not among (check the current set live at
    [permission modes § Auto-approve file edits with acceptEdits mode](https://code.claude.com/docs/en/permission-modes#auto-approve-file-edits-with-acceptedits-mode)
    and [changelog](https://code.claude.com/docs/en/changelog)); every other Bash command outside
    the built-in read-only set still prompts. A per-call permission prompt is expected behavior
    here, not a misconfiguration.
  - **`plan` prompts only on its no-classifier branch.** Plan mode still *runs* shell commands (it
    blocks source edits, not commands). When auto mode is available and `useAutoModeDuringPlan` is
    on, which is the default, the classifier reviews them "instead of prompting you"; in a session
    with bypass permissions available plan mode's blocks are not enforced at all and the command
    runs unprompted; only otherwise do commands outside the read-only set prompt
    ([plan mode](https://code.claude.com/docs/en/permission-modes#analyze-before-you-edit-with-plan-mode)).
  - **`auto`, `dontAsk`, and `bypassPermissions` resolve the call without a prompt.** Auto mode
    "lets Claude execute without routine permission prompts", routing uncovered actions to a
    classifier that approves or blocks them; `dontAsk` auto-denies every call that would otherwise
    have prompted, so an uncovered wrapper invocation is refused outright with no classifier and no
    prompt; `bypassPermissions` executes it immediately
    ([permission modes](https://code.claude.com/docs/en/permission-modes#eliminate-prompts-with-auto-mode)).
    **`--permission-prompts none` is the unattended form that keeps the mode.** From Claude Code
    v2.1.259, `claude -p --permission-mode auto --permission-prompts none` leaves auto mode and its
    classifier in place and denies only a call that would have prompted. It is not `dontAsk` (which
    denies every uncovered call with no classifier) and not `bypassPermissions`. Denials are
    readable from stream-json `permission_denials`. **Claim, basis, as of, recheck:** that
    sentence, [headless](https://code.claude.com/docs/en/headless#turn-off-permission-prompts-in-unattended-runs)
    and [changelog](https://code.claude.com/docs/en/changelog) 2.1.259, 2026-09-28, and that
    headless section dropping the flag or changing what it denies.
    So a merge or thread-resolution call can be **denied without ever surfacing**. Do not wait on a
    prompt that will not arrive; under auto mode read the denial in `/permissions` → **Recently
    denied**. An explicit `permissions.ask` rule still forces a prompt in `auto` and
    `bypassPermissions`; in `dontAsk` it is denied instead.

  A narrow allow rule would not rescue this even if one matched: narrow Bash allow rules do carry
  into auto mode and resolve before the classifier, but `autoMode.classifyAllShell: true` suspends
  every one of them while auto mode is active
  ([auto-mode config](https://code.claude.com/docs/en/auto-mode-config#route-all-shell-commands-through-the-classifier)).

**Verification record for this block.** The claims above are verified 2026-09-06 against Claude
Code 2.1.263. The wrapper-strip list and the read-only carve-out come from
[permissions](https://code.claude.com/docs/en/permissions#process-wrappers), which states that the
list "is built in and is not configurable". The mode names, the `manual` alias from v2.1.200, and
the plan-mode branch on `useAutoModeDuringPlan` being on by default come from
[permission modes](https://code.claude.com/docs/en/permission-modes#available-modes). The plugin
`bin/` PATH claim rests on
[anthropics/claude-code#68066](https://github.com/anthropics/claude-code/issues/68066), which
is closed as not planned, so the behavior
stands unfixed. Recheck when either docs page stops
carrying the quoted spans, when a release note names permission modes, `classifyAllShell`, plugin
`bin/` PATH handling, or the wrapper-strip list, or when that issue reopens or closes as completed.

The `<plugin-root>/scripts/` path is the only invocation form. Every command spelled below as
`source-control-babysit-<x> …` is launched this way.

Capture the wrapper's output first, then parse its JSON in a *separate* step rather than piping the
wrapper into an interpreter (`… | python`, `… | jq`): an interpreter-in-pipeline trips the
auto-mode safety classifier and blocks the call before the wrapper runs.

- Both wrappers **fail closed**: invoked without `--allowed-owners`, they exit `3` and refuse to
  act. The read-only forms are `source-control-babysit-merge owner/repo#42 --allowed-owners
  <watched-owners> --self-logins @me,<self-logins> --state-dir <state-dir>` (merge-readiness gate) and
  `source-control-babysit-resolve-thread
  owner/repo#42 --allowed-owners <watched-owners> --extra-bot-logins <extra-bot-logins>
  --self-logins @me,<self-logins>` (thread list).
- **What the merge gate actually evaluates.** It gates on GitHub's own `mergeStateStatus == CLEAN`
  plus explicit cross-checks of its own: branch rules, review decision, unresolved threads, the
  check rollup keyed by check type and name, head match, and base freshness (next bullet). It
  reports the exact `blockers` list.
  React to those blockers; never bypass the gate. One reading caveat: a `ready: false` immediately
  following a `ready: true` on the same expected head is often GitHub's own mergeability recompute
  lag, so re-run the read-only check once before treating it as a real block.
- **`CLEAN` is not proof the PR was tested against the live base.** GitHub regenerates a PR's test
  merge commit only on a push, a merge-base change, or once the last one is 12 hours old, and
  states that this leaves mergeability checks, conflict reporting, and rule enforcement unchanged.
  So the gate keeps trusting `CLEAN` for mergeability; what can be up to 12 hours behind the base
  is the merge commit `pull_request` CI ran against. Only a strict up-to-date rule (`BEHIND`) proves
  the head is current at merge. Under a base whose rulesets carry neither that rule nor a merge
  queue, `CLEAN` is not proof of freshness, so when the gate runs on an otherwise-ready PR it
  compares the head against the live base and holds it if it is behind or the compare cannot be
  read (`baseFreshness` in the output). The compare runs at gate time, including when the gate
  arms `--auto`; an auto-merge already armed is not re-checked if the base moves afterwards, a
  race that predates this check. The snapshot reports the same head
  `branch_freshness.state == "behind"`, and [freshness.md](freshness.md)'s refresh clears the
  hold; a compare that keeps failing holds the PR until a human acts. A merge-queue base makes no
  compare. Only rulesets are read, not classic branch protection. **Claim, basis, as of, recheck:** that
  regeneration rule,
  [changes to test merge commit generation](https://github.blog/changelog/2026-02-19-changes-to-test-merge-commit-generation-for-pull-requests),
  2026-10-02, and a GitHub changelog entry that changes test-merge regeneration or says it now
  affects mergeability. The loose-base and merge-queue decisions carry their own record in
  [freshness.md](freshness.md#upstream-drift-record-for-the-loose-base-and-merge-queue-decisions).
- **`--self-logins @me,<self-logins>` rides on every merge form too**, read-only and mutating
  alike. `@me` resolves to your own `gh` login and the `babysit_self_logins` extras follow it; drop
  the trailing `,<self-logins>` when that value is empty. On the merge gate this flag is what
  exempts your own PRs from the unprotected-base hold, and only **on the default branch** (see the
  unprotected-base bullet below). Without it your own PR is classified as a non-self author and
  held.
- **`--extra-bot-logins <extra-bot-logins>` rides on every resolve-thread form**, listing and
  mutating alike, whenever `babysit_extra_bot_logins` is configured. Bot classification is what
  decides which threads the resolver may touch at all, and structural detection cannot see a
  registered non-structural bot account (no `[bot]` suffix, API `__typename` of `User`); omitting
  the flag silently reclassifies that account's threads as human and skips them in worker tier.
  Omit the flag only when the key is unset.
- **The review-settle pair rides on every merge form** when `babysit_review_bot_logins` and
  `babysit_review_settle_minutes` are both configured: `--review-bot-logins <review-bot-logins>
  --review-settle-minutes <review-settle-minutes>`. Dropping it from a merge command silently
  merges inside a re-review's latency window, and supplying
  one half without the other is a usage error (exit `2`) rather than a partial hold. Omit the pair
  only when **both** keys are unset: the pair is `userConfig`-only, and a repository's declaration
  of either key never supplies or changes it. See [Review-Settle Hold](safety.md#review-settle-hold).
- **`--stacked-prs` rides on every merge form, read-only and mutating alike, when
  `babysit_stacked_prs` is `true`**, and is omitted otherwise. A read-only check without it reports
  a stack layer held while the merge with it would land the stack, so the two must agree.
- **`--state-dir <state-dir>` rides on every merge form, read-only and mutating alike.** It is how
  a merge request left pending on GitHub stays visible to later runs ([Async Merge Path](safety-merge-lanes.md#async-merge-path)); the gate
  writes nothing else there.
- **`babysit_review_settle_minutes` set with `babysit_review_bot_logins` unset is a configuration
  error, and it must be refused here rather than rendered away.** Omitting both flags because one
  key is missing is the one case the CLI's exit `2` cannot catch: the lone flag never reaches it,
  so the merge proceeds with the hold silently dormant under a setting that looks active. Stop and
  report the misconfiguration instead of constructing the merge command. The converse is not an
  error. `babysit_review_bot_logins` alone is the review-trigger module's own configuration and
  leaves the settle hold correctly dormant.
- **`--self-logins @me,<self-logins>` rides on every resolve-thread form too**, listing and
  mutating alike, always (`@me` resolves your own `gh` login; append `babysit_self_logins`
  extras). The bot-only classifier (`project_thread`'s `botOnly`) requires a bot opener **and**
  inspects every other fetched participant, so the worker's own reply to a bot thread (a
  classification reply, a `Fixed in <sha>` follow-up) is itself a comment the classifier sees.
  Without `--self-logins` that reply is indistinguishable from a genuine third-party human joining the
  thread: `botOnly` goes false, which locks the thread out of the default bot-only scope, and
  `--include-human` stays unset by design in worker/safe modes, so nothing lifts it back in and a
  bot thread the worker correctly handled is permanently unresolvable by the normal flow.
  `--self-logins` marks the caller's own posting identity as neutral for that test instead, and
  neutral as a reply only: the opening comment must still be an actual bot's, so a thread the
  worker itself opened stays out of scope even after a bot replies to it (`review-discipline.md`
  D7.5 forbids resolving your own threads). Omit the flag only when `babysit_self_logins` is unset.
- The merge wrapper mutates only with `--merge --expected-head <post-push-head-sha> --method
  <merge-method>`, and rejects `--allow-unpinned-head` outright. There is no unpinned merge. A
  missing pin, or a pin that no longer matches the live head, refuses the merge: re-snapshot and
  reassess the new head rather than reaching for an override, so no unattended unpinned merge
  exists. The pin is carried through to GitHub's own server-side head match (the async merge API's
  `sha`, or the CLI merge's head match, [GitHub](../../../reference/providers/github/babysit-prs/safety.md#cli-merge)), so the refusal holds on GitHub's side as well as in
  the wrapper. Which API merges is in [Async Merge Path](safety-merge-lanes.md#async-merge-path).
- An immediate `--merge` run follows `gh pr checks <N> -R <owner>/<repo> --required &&` in the
  same command, the required-checks-first form of the
  [merge command](../../../reference/providers/github/pull-request/merge.md#merge-command), which
  also says what to do when that prefix stops the merge. A run that arms (`--auto`) or enqueues
  (`--unattended`, or any run on a base that requires a merge queue, per **Merge queue** in [Async Merge Path](safety-merge-lanes.md#async-merge-path))
  is not immediate and takes no prefix.
- The merge wrapper never uses `--admin`, and it cannot resolve threads, post replies, or
  force-push. It merges or it refuses.
- The merge CLI refuses a dependency-manager-authored PR absent `--allow-dependency`, and refuses
  to merge on an unprotected base, meaning zero required reviews and zero required status contexts,
  when the PR author is not one of `<self-logins>`, or when a `<self-logins>` author's base is not
  the repository's default branch, absent `--allow-unprotected`. The self exemption covers the
  solo-owner repository whose default branch carries no rules; it does not cover a merge onto
  another branch (a stack layer, or any other feature-onto-feature merge), where the default
  branch's required checks never governed the merge. `--stacked-prs` changes this for a native
  stack layer only ([Async Merge Path](safety-merge-lanes.md#async-merge-path)). Both
  overrides are human decisions, never passed autonomously. The held dependency-manager set is the
  built-in dependabot/renovate bots plus, when `babysit_extra_dependency_manager_logins` is
  configured (non-empty, not a literal unexpanded token), the logins appended via
  `--extra-dependency-manager-logins <extra-dependency-manager-logins>`. Supply it on every merge
  command below, exactly as `--method` is, or those extra bots are not held.
- The merge wrapper's `--autopilot-merge-tier` flag layers the tier criteria (issue-linked,
  lane-authored, no blocking label, a distinct-bot approval on the live head, no human blocking
  comment) onto the base gate. It is **fail-closed**: the umbrella flag refuses (exit `3`) unless
  `--lane-logins` and `--approver-bot-logins` are non-empty and the effective block labels are
  non-empty (the `--block-labels` fallback plus the target repository's `babysit_merge_block_labels`;
  the gate checks that set after it reads the repository's policy). Supplying any of those three
  flags without the umbrella is a usage error (exit `2`). Absent the flag the gate applies only
  its base criteria, so worker and autopilot merges are gated as on the base path. This
  tier is only ever wired when `babysit_autopilot_merge_tier` is enabled.
- The resolve wrapper's mutating forms are `--autonomous --resolve` (worker tier, constrained by
  the pre-push-outdated rule in [orchestration-workers.md](orchestration-workers.md#worker-contract)), `--resolve --include-human` (autopilot's
  addressed-thread widening), and `--independent-resolver --resolve` (the evidence-gated third
  mode below). `--autonomous` admits only threads GitHub marks `isOutdated`. The worker must
  additionally confine its resolves to threads already outdated in the pre-push snapshot; that
  pre-push-outdated rule is agent discipline, not machine-enforced, so a thread a worker's own push
  merely displaced (`isOutdated` flipped while both comment pins still match) is still resolvable by
  the script. Under `--resolve --include-human` the script still cannot merge, post replies, or
  dismiss reviews.
- **`--own-pr-lane-logins <lane-logins>` rides on every worker `--autonomous` resolve form** when
  `babysit_lane_logins` is set; omit it when unset. Unset, the resolver takes the lane login from
  the repository's `merge.agent-identity` in `docs/conventions/pr-pipeline.yaml`, only when the PR's
  base commit and the default branch head declare the same one, never from the PR head: a person
  merges that file, so a repository value that widens what the worker resolves stays reviewed
  ([ADR 0039](https://raw.githubusercontent.com/melodic-software/claude-code-plugins/main/docs/adr/0039-keep-babysit-identity-keys-in-userconfig-and-move-repository-keys-to-the-cascade.md)). The setting wins when set; with neither, the own-PR refusal holds. `--autonomous` refuses a PR whose author is a
  self login, because the resolver would be the actor whose permission slip it is. This flag is
  the one exception: on such a PR it admits a thread only when the latest reply from a lane login
  other than the opener is address-feedback's fixed disposition (`LANE_FIXED_HEADER` in the
  script), so the claim that the finding is handled comes from the lane. A left-open disposition
  (`INCORRECT`, `UNCERTAIN`, `VALID (defer)`) is no answer. Every other
  `--autonomous` guard still holds (bot opener, `isOutdated`, the severity line that keeps a
  CRITICAL or security thread with a person, one pinned thread). A comment by a self login in the
  thread refuses it too: on an own PR that login is the person who opened the PR. Any other thread
  reports `skipped-own-pr-not-lane-answered`. The flag is refused outside `--autonomous`.
  `--independent-resolver` has no own-PR refusal: its independence is a property of the dispatch,
  not of who opened the PR, and where one shared login opens every PR the refusal blocks every
  grounded deferral. Every other guard of the mode still holds. No permission is added: the resolve runs under
  the PR author's own login ([GitHub](../../../reference/providers/github/babysit-prs/safety.md#resolve-identity-on-a-person-opened-pr)).
- **`--independent-resolver` is a third mode, not a widening of `--autonomous`.** `--autonomous`
  admits only `isOutdated` threads, and `isOutdated` means the referenced code moved, so on a
  prose or documentation PR, where a finding is normally addressed by rewriting elsewhere in the
  file, the anchor never moves and the guard refuses a genuinely addressed finding forever, which
  leaves an autonomous prose lane with no sanctioned route to zero unresolved threads. This mode
  replaces `isOutdated` with two other properties. The first is **independence**: it is dispatched
  to a fresh context that is neither the merging worker nor the author of the fix, so the actor
  resolving is not the actor whose permission slip it is. That is a property of the dispatch and
  cannot be checked by the script, which is precisely why the second half is machine-checked
  here. **Who dispatches it, and the D7.5 ledger the dispatched agent owes before calling the
  wrapper, live in [`independent-resolution.md`](independent-resolution.md)**; this bullet is the
  wrapper's half of the contract, not the route's. Everything `--autonomous` guards besides
  `isOutdated` is retained: bot-only authorship, a
  single pinned `--thread-id` with both TOCTOU pins, and the security/P1 bright line, because this
  is still an unattended path. `--autonomous`, `--include-human`, and `--allow-unpinned-thread`
  are each refused alongside it (exit `2`): the first because the two modes answer for different
  actors, the second because widening authorship in the same call that drops `isOutdated` is the
  combination nothing would guard, the third because there is no unpinned unattended resolve.
  Bulk is refused in **every** mode here, list included: evidence is a claim about one finding.
- **The disposition evidence contract, validated against the world.** `--disposition` names the
  claim and carries exactly its own evidence flag. A mismatched or surplus flag is a usage error,
  so the script always validates what was actually asserted:
  - `fixed` + `--fix-commit <sha>`: the SHA must be **reachable from the PR's current head
    commit**, resolved through the head repository so a fork PR compares correctly. Existence
    elsewhere in the repository is not evidence that this PR carries the fix.
  - `deferred` + `--tracker-item <owner/repo#N|#N|N>`: the item must exist and still be **open**.
    A closed follow-up is not a deferral; it is the finding disappearing. The script cannot check
    D4.6's scope test, so claim `deferred` only for a structural, urgent-but-cannot-land, or
    fix-blocked-on-research finding; a small or medium one is never `deferred`.
  - `linked-pr` + `--linked-pr <N>`: the fix D4.6's scope test placed in a separate PR. `N` must
    be a different, non-draft PR whose head is in the same repository, cited (`#N` or its URL) in a
    **reply** on the thread by someone other than the opener, and **open or merged**: a PR closed
    without merging is the fix disappearing.
  - `incorrect` + `--counter-evidence <text>`: the text must already appear in a **reply** on the
    thread, posted by **someone other than the thread's opener**. Excluding the opening comment
    alone is not enough: the mandated classification reply restates the finding's own text, so a
    finding bot that also replies on its own thread would supply the very words asserted as the
    rebuttal, the finding rebutting itself. A *different* bot's reply and the caller's own reply
    under a `--self-logins` identity both stay admissible, because those are the independent
    parties the disposition is about. The rebuttal has to be visible where the finding is, not
    only on the command line of the process resolving it.

  Missing, unparsable, or unverifiable evidence **refuses**: refusing leaves the thread
  unresolved, which is the recoverable direction, while a suppressed finding is not. Each refusal
  is its own per-thread `action`: `refused-fix-commit-not-on-head`,
  `refused-tracker-item-not-found`, `refused-tracker-item-not-open`,
  `refused-counter-evidence-not-found`, `refused-linked-pr-not-cited`,
  `refused-linked-pr-not-found`, `refused-linked-pr-closed`, `refused-linked-pr-fork`, `refused-linked-pr-draft`, and `refused-evidence-unverifiable` for an API that could
  not be consulted, kept distinct so an outage is never reported as a false claim. **Only a
  confirmed HTTP 404 earns an evidence-specific refusal.** Every other operational failure, whether
  403, 429, 5xx, a timeout, an unreachable API, or no HTTP response at all, reports
  `refused-evidence-unverifiable`, because telling a caller to replace evidence that may be
  perfectly valid is the wrong instruction when the real fix is to retry. Evidence is validated in
  list mode too, so a dry run proves the evidence rather than predicting the resolve, and a
  `--thread-id` whose pins have already drifted reports `refused-stale-pin` in list mode as well.
  A dry run predicts what `--resolve` would actually do, in every mode.
- **A multi-finding thread is refused outright** (`skipped-multi-finding-thread`). One
  `--disposition` is a claim about one finding, while `resolveReviewThread` clears the whole
  thread and drops every comment it carries out of the readiness denominator, so evidence for
  finding A would suppress an unaddressed finding B and let the merge gate pass over it. This is
  the D7.5 whole-thread eligibility rule (`reference/review-discipline.md`) enforced
  mechanically rather than left to the caller. The count comes from the shared severity
  vocabulary over the thread's own comments, with a self classification reply's table rows
  stripped so the worker's own echo of a finding is not counted twice, and it fails closed: a
  truncated comment page could hide another finding, so an unknown count refuses too. Such a
  thread escalates. The guard is scoped to this mode alone. `--autonomous` rests on `isOutdated`,
  which GitHub computes for the thread as a whole rather than per finding, so it carries no
  per-finding claim to under-cover.
- **Thread-pin pair rule.** Any `--thread-id` resolve must also pin both
  `--expected-comment-count <n>` and `--expected-last-updated <ts>`, read from that thread's
  `commentCount` and `lastCommentUpdatedAt` in the same list output used to vet it. The wrapper
  refuses a target whose live comment count or latest comment-edit timestamp no longer matches
  either pin, so a reply added or a comment edited after vetting blocks that thread instead of
  being silently swept in. A thread id alone is never enough (the live thread is re-fetched at
  execution time), and a comment count alone is never enough (an edit leaves the count
  unchanged). The pins enforce **comment state only**: drift in the comment count or the latest
  comment-edit timestamp blocks the thread, and nothing else about the thread is pinned. A
  `--resolve --thread-id` missing either pin is refused before anything is fetched or resolved,
  unless the caller supplies the explicit `--allow-unpinned-thread` override, which belongs to no
  unattended path (`--independent-resolver` refuses it outright).
- **Parse JSON, never trust exit codes alone.** Both wrappers emit structured JSON; confirm what
  actually happened from each target's `action` field. For a resolve, exit `10` is a reliable
  "nothing was resolved" signal (a stale pin refused, the thread was skipped, or the mutation
  failed), but exit `0` is not by itself proof of success for a given thread. It also covers
  list mode and a multi-thread run where some other thread resolved while this one did not.
  Treat a thread as cleared only when its own entry shows `"action": "resolved"`, and a merge as
  performed only when the merge output's `action` field says so and `merged` is true;
  `"action": "auto-merge"` means armed, not merged, and `"action": "enqueue"` with
  `enqueued: true` means queued, not merged. The resolve action vocabulary is
  `resolved` against `skipped-*`, the `refused-*` family (`refused-stale-pin` and the evidence
  refusals above), and `resolve-failed`; read the run's `resolvedCount`/`eligibleCount` summary
  alongside the per-thread entries before reporting or re-checking the merge gate.
