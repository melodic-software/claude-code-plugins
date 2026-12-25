# Bot Feedback

Classification and disposition policy for review feedback. Classify structured state before
interpreting prose. The shared per-PR discipline lives in the plugin-level file
`<plugin-root>/reference/review-discipline.md`: evidence-based comment state, structured
finding extraction, and the per-finding D1-D7 verification gates. Apply it as written and never
restate it here. Angle-bracket slots (`<state-dir>`, `<advisory-fix-round-cap>`) are filled from the
effective-configuration block in this skill's `SKILL.md`, which renders every key's resolved
value and its unset fallback; `<state-dir>` is the `state/babysit-prs` subdirectory of the plugin
data directory.

## Bot Identity Detection

Bot identity is detected structurally, never by hardcoding logins: on GraphQL surfaces a bot
author has `author.__typename == "Bot"` (login without suffix); on REST surfaces the login
carries the `[bot]` suffix. The `babysit_extra_bot_logins` configuration key, shipped empty, is the
only config-fed fallback, for automation accounts that post as ordinary users; it extends, never
replaces, the structural check.

## Blocking

- The GitHub review decision is `CHANGES_REQUESTED`.
- Observed checks fail, are cancelled/stale, or remain incomplete. Treat `NEUTRAL` and `SKIPPED`
  as terminal success-like conclusions.
- A bot reports an explicit `P0`, `P1`, actionable `P2`, high-severity defect, regression, or
  required fix.
- An approval-gate bot explicitly says it is not approving and its comment carries findings.

## Nonblocking But Material

- A bot reports that it could not run or encountered an execution error.
- An explicitly optional check is flaky or unavailable and needs user triage.
- Advisory feedback remains after approval.
- Merge state is temporarily `UNKNOWN`.
- A review-bot comment that states an explicit approval or non-blocking verdict (for example
  `Approve`, `ready to merge`, `none of the observations are blocking`) and contains no
  required-fix, `P0`, `P1`, or regression language. This applies prose parsing only after
  structured state: a `CHANGES_REQUESTED` review stays blocking, and an ambiguous or negated
  verdict stays blocking (fail-safe).
- A bot not-approval whose only stated reason is that its underlying reviewer skipped or could
  not run (for example a usage limit) and that contains no findings. Report it once; whether to
  lift the limit is a user decision.
- A blocking bot comment whose id has a recorded disposition (see Feedback Dispositions below).

Respect structured approval state and negation before text heuristics rather than treating bare words
such as `bug`, `failed`, or `not present` as blockers.

## Repository Triage Rubric

A target repository may keep a review-bot triage rubric: the `## Review-bot triage rubric` section of
its `config/source-control.md` (or `docs/conventions/source-control.md`), read at the PR's base branch once per pass. Its format,
matching, confidence levels and limits are defined once in
`<plugin-root>/reference/config-resolution.md` ("Review-bot triage rubric"); apply it as written there.
A matching row sets the expected classification of a bot finding before the D1-D7 gates run; it never
dismisses a security or data finding, never changes Human Feedback below, and never overrides
structured `CHANGES_REQUESTED` state. Babysit runs with no one to answer, so an `ask` row never
prompts: classify the finding UNCERTAIN, reply that the repository's rubric routes it to a person,
leave the thread unresolved, and report it as material feedback.

A disposition covers a whole feedback item, and one bot comment often packs several findings. Split
the item into its findings first ([review-discipline.md](../../../reference/review-discipline.md) §2),
match each finding on its own, and record `--reason rubric` for a blocking item only when every
finding in it matched a `dismiss` row. When any finding matched no row, or matched a `fix` or `ask`
row, record no rubric disposition: the item stays blocking and each finding takes the D1-D7 path,
with the rows that did match applied to their own findings. The worker's report names the deciding
row for each finding.

## Feedback Dispositions

After triaging a blocking bot feedback item as an approval, stale, or non-actionable, the
orchestrator records a durable disposition, under that PR's worker lease and before acting on the
triage result, so later snapshots stop re-flagging it as a blocker:

```text
python "<skill-dir>/scripts/manage_feedback_ledger.py" dispose --pr owner/repo#42 --expected-head-sha <head-sha> --feedback-id "comment:123456789" --reason approval --lease-token <worker-token> --state-dir <state-dir> --apply
```

- `--feedback-id` is the snapshot feedback id, verbatim; the helper requires stored snapshot
  state, the id present among that PR's blocking or material feedback ids, and the PR's worker
  lease.
- Dispositioned ids leave `blockers` and surface as material feedback with a `disposed_reason`,
  reported once through the new-feedback diff.
- A disposition never overrides structured `CHANGES_REQUESTED` review state; only GitHub resolves
  that.

## Advisory Fix-Round Cap

Autonomous fix rounds addressing advisory bot findings (`P2` or other nonblocking suggestions)
are counted per PR in the durable feedback ledger. Keep iterating and driving the PR toward
mergeable as long as each round makes real progress or responds to a genuinely new finding, rather than
stopping after a small, arbitrary number of rounds while real, still-fixable advisory findings
remain. Record each round write-ahead, before starting the fix, keyed by the snapshot head SHA
the findings were observed on, with one `--finding-class` per finding carrying that finding's
`safety.md` (a)/(b)/(c) provenance class:

```text
python "<skill-dir>/scripts/manage_feedback_ledger.py" record-advisory-round --pr owner/repo#42 --expected-head-sha <head-sha> --finding-class c --finding-class c --finding-class b --lease-token <worker-token> --state-dir <state-dir> --apply
```

The classes are what makes the second-consecutive-all-(c) non-convergence tripwire evaluable after
context rollover, so the helper refuses a round recorded without them. It reports the round's
`composition` and the resulting `non_convergence_tripwire` verdict back to the caller, the read
that arms the round being recorded, and the snapshot carries the verdict over the rounds recorded
so far under `advisory_fix_rounds` for the next worker.

`<advisory-fix-round-cap>` bounds advisory-only fix rounds (default `3`, aligned with
`pr-pipeline.yaml` `loop.review-rounds: 3`) so a PR converges cleanly rather than chasing endless
cosmetic rounds: fix valid round-1 cosmetic nits cleanly, then converge on round 2+ per the
repository's triage rubric rather than pushing standalone advisory-only commits.
The helper refuses a round beyond that ceiling; from then on report new advisory findings and
wait for the user, after verifying actual thread content per `safety.md`'s Verify Before
Escalating Non-Convergence section. Clear blocking defects, meaning failing checks, `P0`, `P1`,
`[error]`, and regressions, are never capped. The snapshot surfaces the counter as `advisory_fix_rounds` and
adds a material finding when the cap is reached.

## Bot-Authored PRs: Dependency Bump Vs. Reviewed Content Return

Not every bot-authored PR is a dependency-acceptance decision. Distinguish by what the PR's diff
actually is, not by hardcoding a bot's login:

- **Dependency-manager PR** (Dependabot, Renovate, or an equivalent, detected structurally per
  Bot Identity Detection above and extended by
  `babysit_extra_dependency_manager_logins` for the dependency hold and, for bot identity, by
  `extra_bot_logins`): the diff bumps a pinned external
  dependency version (a lockfile, a manifest version field, a pinned Action SHA/tag for a
  third-party action). Accepting the new version is a human policy call. Dependency-manager PRs
  are never merged autonomously in any tier. `SKILL.md` states the invariant, and the merge
  wrapper enforces it mechanically (`safety-wrappers.md`, Guarded Mutation Wrappers). The wrapper matches a
  built-in dependency-manager login set (dependabot/renovate); a non-dependabot/renovate dependency
  bot an operator runs is added to that hold via `babysit_extra_dependency_manager_logins`.
- **Policy/content-sync bot PR**: the diff is this repository receiving content it does not own
  back from an upstream repository, through a mechanism the repository itself declares (for
  example a sync manifest naming which local paths are managed from where). This is the reviewed
  return path for a change already authored and reviewed upstream, not a new dependency to
  accept. Ordinary fix-or-escalate and merge-when-green rules apply exactly as for a
  human-authored PR; do not hold it for a dependency-acceptance instruction that was never meant
  to gate it.

When the two are hard to tell apart from the diff alone, check whether the changed paths are
declared managed by a sync mechanism the target repo documents; if the repo declares no such
mechanism, default to treating an unfamiliar automation-authored PR as a dependency-acceptance
hold, the safer default when the structural signal is absent.

## Ignore For Auto-Fix

- Praise, summaries, duplicate bot chatter, and stale feedback superseded by a newer approval.
- Human-authored feedback, outside autopilot's addressed-thread widening. See Human Feedback
  below: classify and reply per the shared discipline, never auto-fix.

## Human Feedback

- `CHANGES_REQUESTED`, explicit blocking language, and unresolved inline human threads remain
  active stop-and-ask conditions until GitHub state resolves them. Escalate; never fix or
  resolve past them.
- Ordinary human comments are classified, replied to with evidence, and surfaced per
  `<plugin-root>/reference/review-discipline.md`, never auto-fixed, and never resolved
  on the human's behalf, outside autopilot's addressed-thread widening. Report each new stable
  comment id once, and do not keep an otherwise unchanged PR permanently active after the
  notification has been recorded.
