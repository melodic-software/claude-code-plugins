# Changelog for the loop-lane convention

Notable changes to the loop-lane contract. The contract is versioned by SemVer; a change to the
topology, the escalation contract, the capability-tier vocabulary, or any loop-layer invariant is a
major bump, and additive guidance is a minor bump. A new model release re-audits the capability-tier
table (§3); drift found by that audit is recorded here.

## [23.0.0] - 2026-12-23

Major: the capability-tier vocabulary changes (§3). No lane runs on another model.

- **`fast` is now `balanced` (§3).** The tier that lanes use for mechanical items has the name that
  the organization's model levels give it. `fast` stays the name of the level below it, which no
  lane uses.
- **The alias column is gone (§3).** `levels.json` in `melodic-software/standards` names the alias
  of each tier, and the tier table links to it instead of keeping a second copy.

## [22.2.2] - 2026-12-22

Patch. `harness-problems.md` names the one reader of the problem records, `/work-items:attend-queue`,
and says their text never goes to a tracker. No topology, escalation contract, capability tier, or
invariant changes.

## [22.2.1] - 2026-12-16

Patch. Repoint the `Configure sandboxing` link in `invariants-sandbox.md` from `sandboxing` to
`sandbox-setup` after the upstream Claude Code sandboxing docs split. No topology, escalation
contract, capability tier, or invariant changes.

## [22.2.0] - 2026-12-14

Minor. Two more compare outcomes release the eval hold; no topology, escalation contract,
capability tier or invariant changes.

- **A selection-only tool refusal releases the eval hold.** A compare run whose selected cases all
  need a tool compare mode does not grant records `compare-selection-not-granted`. It now releases the
  hold the way `compare-tool-not-granted` does: the PR merges once `/evals:validate` passes, and the
  cases run in a default-branch suite, the only run that grants their tools.
- **A compare VOID on main's arm alone releases it too.** A compare whose only void reason is `the
  before arm did not read VALID` takes the same route, since main's text, not the PR, failed.
- `operator-steering-confirm.md` points to the cannot-compare route in `docs/review/evals.md`
  instead of listing the outcomes that release an eval hold.

## [22.1.1] - 2026-12-14

Patch. The "No standing discipline pass" invariant names the gates per lane: `CI Status` and the
merge gate for every lane, and the admission gate for the Worker lane only, since the Merge lane has
none; `capability-aliases-windows.md` says the same. No topology, escalation contract or capability
tier changes, and no invariant's meaning changes.

## [22.1.0] - 2026-12-13

Minor. A compare run requires the eval hold; no topology, escalation contract, capability tier or
invariant changes.

- **A compare run starts only on a held pull request (Cross-lane PR hold).** `Compare Prepare`
  fails before any arm runs unless the pull request carries `do-not-merge`, so no lane merges it
  while the arms run and the record still finds it open.
- **The compare group is bounded.** `pr-run-plugin-evals` keys each stage after `compare-prepare`
  by a hash of the target, `case`, `cases` and `tag`, since GitHub refuses a group of 400 characters
  or more and a long `cases` list started no job.
- **Compare prepares queue per pull request (`queue: max`).** Several dispatches on one pull request
  prepare one at a time, and a newer run of the same selection cancels an older run's arms once its
  own prepare finishes. An older run already past its arms can still post a record for an unmoved
  head.

## [22.0.1] - 2026-12-13

Patch. The autonomy-ladder policy names the trust-hold label as `provenance: untrusted`, the label
the merge-hold code defines, in place of `work-class: untrusted-provenance`. The babysit trust hold
already refused both, since it matches any linked-issue label containing `untrusted`; checks that
match the exact label, such as the briefed-issue admission check, read only `provenance: untrusted`.
No topology, escalation contract, capability tier or invariant changes.

## [22.0.0] - 2026-12-13

Major. The subagent discipline preamble invariant is gone: a lane runs no once-per-cycle
`/discipline:sweep-all` batch pass, and its dispatch briefs carry no discipline preamble or inline
fallback. Lane output rests on the admission gate, `CI Status`, and the merge gate, the premise
`capability-aliases-windows.md` already gives for no routine per-cycle review. The merge-lane prompt
drops the second-opinion subagent on every non-trivial resolution; the fresh-context independence
requirement stays on the explicit-`autopilot` merge-authority exception only. The Worker and Merge
lane prompts, `work-loop`, `babysit-loop` and `babysit-prs` follow.

## [21.4.5] - 2026-12-13

Patch. The capability-tier alias note states the pending Fable decision itself instead of pointing
at a PR pipeline paragraph that no longer exists. The posting-lanes table gives
`pr-run-plugin-evals` its compare-mode PR comment and adds the seven workflows with external writes
it was missing (`upstream-apply-changelog`, `maintenance-tidy-code-upkeep`,
`maintenance-scan-architecture`, `maintenance-measure-skill-edit`, `maintenance-file-dead-links`,
`maintenance-delete-stale-branches`, `intake-label-outside-actor-activity`), and the details page
gives `post-merge-test-mutation` its single concurrency group. No topology, escalation contract,
capability tier or invariant changes.

## [21.4.4] - 2026-12-12

Patch. The scheduled reader's rows for live re-check, config store and run cap cite the live
`ci-workflows` factory mechanisms at a pinned commit: the per-PR write slot and `head-sha` binding in
`factory-pr-pipeline.yml`, the trusted-base checkout and `trusted-prompts-only` legs that turn off
workspace overrides, and the `--max-turns` cap from `.factory.json` with its `max-turns`
classification. They drop the retired feedback-lane link, `models.profiles`, `turn-cap-restarts` and
the monitoring-lane link. No topology, escalation contract, capability tier or invariant changes.

## [21.4.3] - 2026-12-08

Patch. The cross-lane hold notes no longer describe the retired eval-hold add and release step
(`work-resolve-issue`, the pr-merge release step, `release-eval-hold.mjs`): no workflow adds or
removes that hold, and the person who added `do-not-merge` removes it when the evals rules let the
PR merge. The intake injection hold names its current home, rule 1 of the ci-workflows intake
prompt, in place of the retired `intake-triage.yml` and `apply-verdict.mjs`.

## [21.4.2] - 2026-12-08

Patch. Some spokes name current CI workflows: the posting-lanes table lists the `factory-*`
callers in place of the retired pr-unblock, pr-refine, pr-merge, intake-reenter and work-unblock
rows and their details; the merge holds, cost hold, autonomy ladder and scheduled reader cite the
`babysit-prs` gate, `merge-holds.mjs` and the factory callers; the telemetry, pacing, cycle-budget
and stall invariants name the telemetry comment's durable-state block instead of issue numbers;
the lane-output surfaces drop pinned line links; and the rate-limits binding names its one
launch-prompt template and what `--list` and `--check` print. No topology, escalation contract,
capability tier or invariant changes.

## [21.4.1] - 2026-12-07

Patch. Updated operator steering docs for plugin evals to document `workflow_dispatch` after retiring the `eval: run` label relay workflow.

## [21.4.0] - 2026-12-03

Minor. Layout and discovery update; no topology, escalation-contract mechanism, capability-tier, or loop-layer invariant changed.

- **Progressive-disclosure vertical-slice split.** Split `README.md` (`130 KB`) into a `<5 KB` hub and `41` `<5 KB` vertical-slice spokes, replacing inline `§1`-`§9` numbered sections with direct spoke links while preserving legacy `###` anchor headings on the hub.

## [21.3.0] - 2026-12-03

Minor. Additive guidance; no topology, escalation-contract mechanism, capability-tier or §4 invariant changed.

- **Shared Factory Glossary lookup pointer.** Added `## Shared factory glossary` linking to `standards/process/factory-glossary.md` for canonical cross-repository factory vocabulary lookup.

## [21.2.0] - 2026-11-29

Minor.

- **A stopped evals key releases the eval hold.** A compare run whose arms may not move to the
  subscription token (a PR not written by a listed human) and whose `EVALS_CLAUDE_API_KEY` is off,
  empty or at its credit stop records `compare-key-stopped`, runs no arm, and releases the hold the
  same way as `compare-refused`. The subscription token stays limited to listed humans' PRs.

## [21.1.0] - 2026-11-29

Minor.

- **A second cannot-start cause releases the eval hold.** Beside `compare-refused`, a compare run
  in which every deterministic case of the plugin's whole suite needs a tool compare mode does not
  grant records `compare-tool-not-granted`, runs no arm, and releases the hold the same way. A run
  whose selected cases alone need such a tool records `compare-selection-not-granted` and releases
  nothing.

## [21.0.1] - 2026-11-28

Patch. An implementation fix the Cross-lane PR hold now states; no topology, escalation-contract
mechanism, capability-tier or §4 invariant changed.

- **Eval release takes only its own label.** pr-merge's eval release removes `do-not-merge` only
  when the newest label event and an eval reason line are by the same listed human or by the lanes
  App, the line posted within 10 minutes after the label. A label a person or a lane added for
  another reason stays, even when an eval-only reason line follows it.
- **Person holds record their reason.** work-resolve-issue posts a `reason=person` line on every
  lane PR it holds for a person, eval-gated or not, so a later eval-only reason line cannot
  release it.

## [21.0.0] - 2026-11-27

Major. The Cross-lane PR hold narrows to one mechanism; no topology, escalation-contract mechanism
or capability-tier changed.

- **One hold.** The `do-not-merge` label is the only cross-lane PR hold. A body hold line, a
  "do not merge" phrase and a member's veto comment hold nothing; a lane that needs a hold labels
  the pull request, at creation where it opens one.

## [20.5.0] - 2026-11-24

Minor. Additive guidance; no topology, escalation-contract mechanism, capability-tier or §4
invariant changed.

- **Lane output format.** New [`lane-output-format.md`](lane-output-format.md) sets one shape for
  what a lane posts on a PR comment, check run, step summary and live step log: a heading, a plain
  verdict line, at most five bullets, and the lane-outcome record where the surface carries it,
  with a length limit per surface. Lanes adopt it the next time their posting code changes
  ([#18863](https://github.com/melodic-software/claude-code-plugins/issues/18863)).

## [20.4.0] - 2026-11-24

Minor. The Cross-lane PR hold gains a release reason; no topology, escalation-contract mechanism,
capability-tier or §4 invariant changed.

- **Eval hold, compare run cannot start.** With no record at the head, pr-merge's release step also
  lifts an eval hold when, for every plugin whose skill, agent or context text the PR changes (or,
  when it changes none, every plugin it changes), the
  newest compare run naming the PR, its head and that plugin as its target reads back as trusted
  and ran its `Compare Cannot Start: compare-refused` job to success. The PR merges first and owes
  the default-branch run in `docs/review/evals.md`. A missing record alone still releases nothing.

## [20.3.0] - 2026-11-22

Minor. One posting-lanes row gains an effect; no topology, escalation-contract mechanism,
capability-tier or §4 invariant changed.

- **intake-reenter.** The posting-lanes row adds its replies: one marked comment per issue on a
  listed human's decision `needs-human` holds, and on one whose first line is not exactly
  `**Decision recorded.**`. Neither releases a hold
  ([#18251](https://github.com/melodic-software/claude-code-plugins/issues/18251)).

## [20.2.0] - 2026-11-21

Minor. Additive operator guidance; no topology, escalation-contract mechanism, capability-tier or
§4 invariant changed.

- **Keep the lanes off work a local session owns (§7).** A new paragraph after "Skip an issue"
  documents the session-owned role label (default `session-owned`,
  `config.role_labels["session-owned"]`): a local Claude Code session applies it to work it will do
  itself, the lanes' shared skip step and `list-frontier --autonomous` skip the item, and the
  interactive frontier keeps it. It names when to use it rather than the human-gated label (an
  owner decision is needed) and keeps `attended`/unattended as the word for whether a person
  drives a run.

## [20.1.0] - 2026-11-21

Minor. One more source of the eval-pair record; no topology, escalation-contract mechanism,
capability-tier or §4 invariant changed.

- **A compare run's record releases an eval hold (Cross-lane PR hold).** `pr-run-plugin-evals.yml`'s
  compare mode posts the eval-pair record as `github-actions[bot]` with the run's id beside it, and
  `release-eval-hold.mjs` counts it only when that run reads back as a successful dispatch on the
  default branch whose run name names the pull request and the record's head, and whose Compare
  Record job ran to success (owner decision Q136,
  [#17854](https://github.com/melodic-software/claude-code-plugins/issues/17854)). A listed human's
  record counts as before.

## [20.0.3] - 2026-11-21

Patch. An upstream value corrected, plus wording only; no topology, escalation-contract mechanism,
capability-tier or §4 invariant changed.

- **The `/loop` expiry figure follows Claude Code 2.1.330 (§4, §5, Versioning).** The standing-lane
  expiry record and the three sentences that cite it say a `/loop` or recurring scheduled task
  created on 2.1.330 or later runs up to 30 days while its session keeps running, and one created
  before 2.1.330 still ends at 7 days, where they said seven days for every loop. The record points
  at the 2.1.330 changelog entry beside the scheduled-tasks section and its as-of date moves to
  2026-11-21. The relaunch owner, the restart-request and the clean stop on an expiry hit are
  unchanged.
- **Three passages reworded (§2, §9).** In §2 the escalation record write and the out-of-band
  notification are "further ways to notify about the one filed escalation", where they were
  "notification depth on" it, and §2 "Escalation record write" says "The write is a signal. No lane
  reads the record back", where it said the write "is signal, not storage". The §9 closing sentence
  says a question "the plan or PR body cannot answer is a gap to close before the build starts",
  where it said "the design" and "before the build, not after". The §9 change is intended: the
  section's opening already puts each of the design's answers in a line of its plan or PR body, so
  the sentence now names where that answer is missing. No rule changed.

## [20.0.2] - 2026-11-20

Patch. Wording only; no topology, escalation-contract mechanism, capability-tier or §4 invariant
changed.

- **Pointer records carry no recheck trigger (§3).** The fixed-rules pointer and the alias-binding
  pointer lose their triggers, per the [upstream-drift](../upstream-drift/README.md#required-parts)
  rule, and the `best` note loses its "recheck when that list changes" clause. The Versioning
  section's trigger on a new model still re-reads the alias binding.

## [20.0.1] - 2026-11-19

Patch. Wording only; no topology, escalation-contract mechanism, capability-tier or §4 invariant
changed.

- **Posting lanes.** The `maintenance-file-upstream-drift-issues` row says the workflow runs daily,
  as it now does, where it said weekly.

## [20.0.0] - 2026-11-19

Major: the escalation contract changes (§2).

- **A recorded owner decision lifts a pull request's escalation (§2).** A session removes a lane's
  machine-escalated human-gated label from a pull request when an owner-decisions row or the
  owner's verbatim words cover every reason the escalation names, as an intent, vision or
  primary-design question, and cites that record in a comment on the pull request. Without one the
  label stays the owner's. Operator-parked items, review-lane holds, security stops,
  `security: outside-actor` and the trust, credential, injection and pr-merge person holds stay
  the owner's (owner decision 2026-11-19).
- **Wording only (§3, §4, §6).** Three sentences are reworded with no change in meaning: the
  capability-tier rationale, the autonomous-pipeline reminder, and the rate-limits backoff note.

## [19.10.1] - 2026-11-18

Patch. Wording only; no topology, escalation-contract mechanism, capability-tier or §4 invariant
changed.

- **Restated upstream behavior cut to pointers.** Eight passages stop restating Claude Code
  behavior and keep the rule this contract owns, with the anchored pointer: HTTP hook header
  interpolation and failed POSTs (§2), the classifier fallback gap (§3), the status line fields
  behind "no lane claims a token count" (§4), fork versus non-fork subagent context (§4), `/loop`
  being bundled, the fixed-interval shape's cron jitter, how a fixed-interval loop stops (§5), and
  what `--permission-prompts none` does (§5 Permission modes).

## [19.10.0] - 2026-11-17

Minor. Additive guidance; no topology, escalation-contract mechanism, capability-tier or §4
invariant changed.

- **§9 Designing a new pipeline.** Seven questions a new lane, workflow or pipeline's design
  answers before it is built: what starts it, what a run changes, what starts the next run, where
  a person re-enters, what stops a duplicate run, how a person does what the agent does, and the
  pipeline drawn in lanes.

## [19.9.1] - 2026-11-17

Patch. Wording only; no topology, escalation-contract mechanism, capability-tier or §4 invariant
changed.

- **Floor-drift exception list.** The in-file annotation comparison names `# lane-coverage-ok:`
  alone: `scripts/check-silent-skips.sh` reads its quiet-skip exemptions from
  `scripts/silent-skip-exemptions.txt`. The paragraph now states where `check-lane-coverage.sh`
  reads that annotation: a trailing comment on the job key, or the contiguous comment block above
  it.

## [19.9.0] - 2026-11-17

Minor: additive guidance. No topology, escalation-contract mechanism, capability-tier or §4
invariant changed.

- **Three-session topology table gains a brake-or-accelerator column.** The worker loop and the
  babysit lane are accelerators; the attended queue is neither. The glossary defines both terms.

## [19.8.0] - 2026-11-16

Minor: additive guidance. No topology, escalation-contract mechanism, capability-tier or §4
invariant changed.

- **When work stops for the owner.** A security concern names the surface that runs today and is
  exposed, and in what mode, before it is raised as a question, a plan or a stop; with none, it is
  recorded in one line with the condition that would make it matter, and nothing is asked.

## [19.7.1] - 2026-11-15

Patch. Wording only; no topology, escalation-contract mechanism, capability-tier or §4 invariant
changed.

- **Subagent discipline preamble.** The `discipline` sweep is invoked when that plugin is enabled,
  and the inline fallback covers a plugin that is not enabled, per the seam-phrasing contract.

## [19.7.0] - 2026-11-14

Minor: additive guidance. No tier, routing rule or §4 invariant changed.

- **Capability tiers gains the scope of security-surface work.** It is work that changes
  authentication, authorization, token or secret handling, permissions, or a network boundary,
  judged beside the work class. §3 is the one statement of that scope; the glossary, the planning
  plugin's plan template, and `implement-dispatch` point at it.

## [19.6.2] - 2026-11-14

Patch. Wording only; no topology, escalation-contract mechanism, capability-tier or §4 invariant
changed.

- **Capability tiers.** The tier table, its fixed rules and the classifier-fallback gap say
  "security-surface work" where they said "security-surface work class": it is a property of the
  work beside its class, not one of the work classes.

## [19.6.1] - 2026-11-11

Patch. Wording only; no topology, escalation-contract mechanism, capability-tier or §4 invariant
changed.

- **Cycle budget.** The contract names `harness-ops` `lanes` `consume-restarts` as the launcher
  that relaunches a stopped lane whose telemetry carries a `restart_request`, once the operator
  registers its OS schedule; until then a budget hit stays a terminal manual-restart state.
- **Permission modes.** An auto-mode classifier denial comes back to the lane session as an error
  tool result, seen in the transcript and `claude logs <id>`; whether it reaches lane telemetry is
  unprobed.

## [19.6.0] - 2026-11-11

Minor: additive guidance.

- **Permission modes gains a launch-options table.** It holds the set an unattended launch passes,
  drawn from what the lanes launcher builds: permission mode by lane kind, model and effort per lane, `-n` on
  `--bg`, and `--permission-prompts none` on `-p` launches from Claude Code 2.1.259. Flags whose
  effect is unproven stay out (owner decision).

## [19.5.0] - 2026-11-09

Minor: additive guidance.

- **The Worker and Merge lane prompts now carry the recovery clause.** Each states, in the lane's
  voice, that retrying after an error and finding missing information are part of the work, that a
  protected path, refused permission or safety control is a boundary to stop at and record rather
  than route around, and that session length is no reason to stop. The reminder paragraph says so
  (owner decision, 2026-11-09).

## [19.4.0] - 2026-11-09

Minor: additive guidance.

- **Claude Fable 5.2 release re-audit of the alias binding (§3, "Alias binding").** From Claude Code
  v2.1.321, `best` resolves to the same model as `opus`, so the frontier tier's "Fable where the
  organization has it" reading no longer holds. The binding stays `best` by owner decision; lane
  dispatch already names `opus` while the Fable rung waits on the owner.
- **The reminder paragraph now says which clauses the lane prompts carry.** The Worker and Merge
  prompts carry the end-of-turn clause and "speak to me only when fully blocked"; the reminder's
  recovery clause, its new deliberate-block sentence included, has no counterpart in them yet.

## [19.3.0] - 2026-11-08

Minor: additive guidance.

- **Lane permission modes move here from root `AGENTS.md` (§5, "Permission modes").** Which mode
  local and CI lanes run in, the read-runner `dontAsk` rule, and the `--permission-prompts none`
  probe record now sit with the launch surfaces. `AGENTS.md` keeps the two rules every session
  loads (no bypass mode, no hook `ask` in a lane) and points here.

## [19.2.0] - 2026-11-06

Minor: additive guidance.

- **A hold records its reason, and an eval hold releases itself (§2, §7).** A hold's explanation
  carries `<!-- pr-hold reason=<reason> -->`. A `reason=eval` hold comes off on pr-merge's next
  scheduled run once a listed human posts
  `<!-- eval-pair verdict=no-loss validity=VALID head=<sha> -->` for the current head (owner
  decision Q-EVAL-HOLD, 2026-11-06). Evidence: finished VALID pairs waited 3.5 to 8.5 hours for a
  hand removal the auto-mode classifier sometimes refused, on
  [#13570](https://github.com/melodic-software/claude-code-plugins/pull/13570),
  [#13572](https://github.com/melodic-software/claude-code-plugins/pull/13572),
  [#13584](https://github.com/melodic-software/claude-code-plugins/pull/13584) and
  [#13624](https://github.com/melodic-software/claude-code-plugins/pull/13624).

## [19.1.0] - 2026-11-04

Minor: additive guidance.

- **`host-run` covers builder work, one item at a time.** The label marks work an agent run or a
  builder session on a host takes, a change to a path the issue lane cannot push included
  (#13261). Builder items are worked one at a time: interview, plan, implement (owner decision
  Q-host-run, 2026-11-04).

## [19.0.0] - 2026-11-04

Major: a loop-layer invariant changes (§4).

- **The phase's zero and drain exits exclude cordoned milestones (§2, §4).** An issue in a milestone
  named by `cordoned-milestones` in `admission-rules.json` does not hold the throughput phase or a
  drain open, and a repository without that file cordons nothing. `/source-control:babysit-loop`
  reads this from its snapshot, and `/work-items:work-loop` from the tracker seam's `milestone` on
  each row, which only the GitHub adapter fills (#13252).
- **Usage-credit consent is stated by launch shape (§3).** The known gap named every unattended lane;
  it now separates CI lanes from local `claude --bg` lanes, with its own upstream record.

## [18.0.0] - 2026-11-04

Major: the escalation contract changes (§2).

- **A failed intake hand-off retries instead of stopping for the owner (§2).** A fix or quarantine
  issue the post-merge demotion alert could not hand to intake triage no longer takes
  `needs-human`: it gets a marker comment each later alert run retries. A red-main record keeps the
  label only when a failing check was over the cap or outside the name charset, which no retry can
  file (#13022).

## [17.0.0] - 2026-11-03

Major: the escalation contract changes (§2).

- **Escalation classes route to a lane (§2).** Gate failure, verification divergence and
  demotion each go to the lane that owns the follow-up, an audited admission rejection stays
  final, and each carries the `needs-human` role label only for a reason or kept control "When
  work stops for the owner" names. Structural-plan approval stops only when the plan changes
  intent or the primary design, as the guardrail escalation contract now says (owner decision on
  #10517, #11024). §2 states the post-merge demotion alert's record rules as #11022 set them: a
  canary, revert or read-back record keeps `needs-human` only until it lifts, and an issue intake
  did not receive gets it because no lane retries that delivery.
- **Kept intake injection hold (§2).** "When work stops for the owner" names intake triage's hold
  on text addressed to the triage run as a kept trust control, with its reason, and an
  `apply-verdict` test shows the hold still stops for the owner (#11024).

## [16.0.0] - 2026-11-03

Major: the autonomy ladder's merge authority changes (§1).

- **No work class gates the babysit loop's partition (§1).** A PR with a close-linked item is
  eligible at a rung once that rung's promotion cells are promoted, as the merge gate maps them;
  an item with no class is treated like any other. C5 stays the one class hold. Promotion evidence
  credits each autonomous merge to the cells of the rung its lane pin names, and a merge with no
  rung gets no credit while its contrary events count against every cell (#12748).

## [15.0.0] - 2026-11-01

Major: §4 gains a loop-layer invariant, and a change to a loop-layer invariant is a major bump (see
the top of this file). No lane mechanic changes.

- **Forge writes converge on rerun (§4).** Every step that writes to the forge (a label, comment,
  branch or pull request) reads the current forge state before writing and leaves the same state
  when rerun after a stop at any point, because lanes restart and are re-dispatched. Restart
  adoption and the escalation duplicate check are named as cases of the rule (#12147).

## [14.0.1] - 2026-11-01

Patch. A default changed; no topology, escalation-contract mechanism, capability-tier or §4
invariant changed.

- **Lane-instance default.** An unset `lane_instance` falls back to a random id made once and kept
  in the plugin data dir, not the machine hostname, which the public telemetry marker published.
  The id stays stable across restarts and distinct per machine. A supplied instance the leak scan
  reads as a hostname is refused before any write.

## [14.0.0] - 2026-11-01

Major: the autonomy ladder's merge authority changes for a work class (§1).

- **C4 at the C3 rungs (§1).** C4 (structural) partitions like C3: the C3 rungs, and the
  `autopilot` + `--merge c3-this-run` widening, admit it once the `C3-auto-merge` cell is promoted,
  with its blocking AI review as the gate and no mandatory human review or merge. C5 stays the one
  class hold. The diff can raise a pull request's recorded class, never lower it, and a diff whose
  class cannot be read fails closed (#9668, #12068).

## [13.1.2] - 2026-11-01

Patch. Wording only; no topology, escalation-contract mechanism, capability-tier or §4 invariant
changed.

- **C5 hold (§1).** The autonomy ladder names untrusted provenance (C5) as the one work-class hold
  no rung, tracked config or invocation argument reaches, matching the unattended merge gate's trust
  hold. C4 (structural) is described as outside the babysit loop partition's rungs, which admit
  classes up to C3, rather than as an unconditional floor (#9668).

## [13.1.1] - 2026-11-01

Patch. Wording only; no topology, escalation-contract mechanism, capability-tier or §4 invariant
changed.

- **Rung names (§1).** The unattended merge gate's rungs are named `merge` (`C2`) and
  `merge-reviewed` (`C3`) where the contract maps each rung to its promotion cells, matching the
  `merge.rung` names in the PR pipeline convention (#7469).

## [13.1.0] - 2026-10-31

Minor. Guidance only: confirms an interim §8 mechanism and adds how to read it; no topology,
escalation-contract mechanism, capability-tier or §4 invariant changed.

- **Cloud-routine state (§8).** The "Bookmark per source" row no longer calls the tracker comment an
  interim store. A one-off routine posted a state record on its first run and read it back on its
  second, a separate cloud session, on Claude Code 2.1.314 (`/harness-ops:behavior-probes` record
  19, #8991). The row also says to find a routine's comments by sentinel marker, because they post
  as the account owner's login.

## [13.0.0] - 2026-10-30

Major: the §4 per-cycle usage sample gains a field every loop-lane body must write, and a change to
a loop-layer invariant is a major bump (see the top of this file).

- **Seven-day delta (§4).** The `usage_sample` now carries `seven_day_delta_pct` beside
  `five_hour_delta_pct`, derived the same way from `seven_day_pct`: `null` on a missing reading on
  either side, a first cycle, or a lower current reading (rollover). An account may report only
  some of the windows; one that reports no five-hour window left both five-hour fields `null` every
  cycle, and with them the lanes' only usage-rate measure. The previous rationale, that a seven-day
  window moves too little per cycle, is removed.
- **The one permitted readback (§4)** still has one purpose, now deriving both deltas: each
  subtraction and its rollover comparison. Measure-only is unchanged: no sample field reaches any
  decision or threshold.

## [12.12.0] - 2026-10-30

Minor. Guidance only; no topology, escalation-contract mechanism, capability-tier or §4 invariant changed.

- **Kept owner holds.** §2 "When work stops for the owner" names the two pr-merge holds the owner
  keeps, a trusted-actor widening and a file listing past the files API's cap, with the reason for
  each. A high path still holds a pull request but no longer stops it for the owner, and only a
  CRITICAL security finding does (owner decision 2026-10-30, #11020).

## [12.11.1] - 2026-10-30

Patch. Corrects a posting-lanes row; no topology, escalation-contract, capability-tier or §4
invariant changed.

- **intake-reenter.** The posting-lanes row no longer says re-entry removes `needs-human`: only a
  listed human removes it, and that removal re-enters an issue at `status: needs-decision`.

## [12.11.0] - 2026-10-29

Minor. Guidance only; no topology, escalation-contract mechanism, capability-tier or §4 invariant changed.

- **Owner threat model.** §2 "When work stops for the owner" quotes section 10 of the owner's
  standing direction (2026-10-29) verbatim: the only actors are the owner's own, holds that guard
  against them come off, the high/critical boundary is a leak, an account compromise or a charge,
  and hardening waits until open issues and pull requests reach zero. `/review:security-review`
  reads its threat model from this record.

## [12.10.0] - 2026-10-28

Minor. Guidance only; no topology, escalation-contract mechanism, capability-tier or §4 invariant changed.

- **The owner's standing direction.** §2 quotes the owner's 2026-10-28 direction for every session
  and lane on deciding from evidence, throughput, efficiency and use of time, and rewords reason 3
  of the stop rule to the owner's current text: a real HIGH or CRITICAL security or cost risk.
- **Session holds.** §2 states that a session does not hold a pull request a lane already judges
  (a Dependabot tier, the security review lane's verdict) on its own concern: it files the concern
  with the lane's owner and labels only for a HIGH or CRITICAL risk it can evidence.

## [12.9.0] - 2026-10-27

Minor. Guidance only; no topology, escalation-contract, capability-tier or §4 invariant changed.

- **Operator steering.** §7 documents the `eval: run` pull request label, which runs the changed
  plugins' eval suites when a listed human adds it, and refuses a plugin whose tree holds a
  symlink or submodule.

## [12.8.0] - 2026-10-27

Minor. Guidance only; no topology, escalation-contract mechanism, capability-tier or §4 invariant changed.

- **When work stops for the owner.** §2 quotes the owner's rule of 2026-10-27 and tables the four
  reasons an item goes to a person (an intent or vision change, an implementation finding that
  alters intent or the primary design, a HIGH or CRITICAL security issue such as a leaked token or
  secret, an account compromise or real money at risk, and anything that can bill the owner), each
  with its label and the lane that decides. It quotes the owner's standing direction on what is
  and is not cost: model usage and promotional API credits are capacity, a breaker or kill switch
  is a safety limit, and any other stop is a defect to fix.

## [12.7.0] - 2026-10-26

Minor. Guidance only; no topology, escalation-contract, capability-tier or §4 invariant changed.

- **AI disclaimer is a setting.** The attend-queue park and hold comments open with the AI
  disclaimer only when work-items' `ai_disclaimer` setting resolves `true`; it defaults to `false`.
  §4's lane-editable config adds that both lanes read `work-items.yaml` for the key (#8650).

## [12.6.0] - 2026-10-26

Minor. Guidance only; no topology, escalation-contract, capability-tier or §4 invariant changed.

- **Lane-editable config.** §4 lists the config each local lane reads at run time that the lane
  could edit: the tracker binding and triage's convention files for work-loop and attend-queue, and
  the `source-control` seam layers for the babysit loop. It names the four conditions a deny rule
  needs at least before it makes such a file read-only (sandbox enabled, `allowUnsandboxedCommands`
  false, no writer in `excludedCommands`, file-writing MCP tools denied), points at the
  harness-config audit for the other escape surfaces, and records that no tracked settings file or
  launch surface sets them for a local lane. The scheduled-reader "Config re-read" row now reads not
  met for local lanes (#7680).

## [12.5.0] - 2026-10-24

Minor. Describes a change in the unattended merge gate's own contract (the babysit-prs scripts);
the babysit loop's C4/C5 partition floor, the topology, escalation contract, capability tiers and
§4 invariants are unchanged.

- **Autonomy ladder.** The C4/C5 floor is scoped to the babysit loop's partition. The unattended
  merge gate reads no work class: it gates on the promotion cells of its effective rung (C2 needs
  `C2-auto-merge`, C3 every C3 cell), and its rung and rung cap remain pacing caps. Its one class-named check is the trust hold on an issue
  carrying `work-class: untrusted-provenance` (#9668).

## [12.4.0] - 2026-10-22

Minor. Guidance only; no topology, escalation-contract, capability-tier or §4 invariant changed.

- **Scheduled reader.** The "Bookmark per source" row names a tracker comment, read back on the
  next run (the §4 telemetry carrier), as the interim store for state a cloud routine keeps between
  runs, and points at the probe tracked in #8991 (#7674).

## [12.3.0] - 2026-10-21

Minor. Guidance only; no topology, escalation-contract, capability-tier or §4 invariant changed.

- **Autonomy ladder.** No rung reaches C4 or C5, quoting the work-class contract's new wording,
  and the pr-merge lane reads no class: it merges on the verifier verdict at the head and refuses
  fork pull requests, so C5 stays human there too (#6140).

## [12.2.1] - 2026-10-21

Patch. Tightens an existing rule; no topology, escalation-contract, capability-tier or §4
invariant changed.

- **Unattended merge rung.** The rung comes from the tracked files read at the pull request's base
  SHA and at the default branch head, the lower of each, so a lowered rung on the default branch
  reaches pull requests opened before it.

## [12.2.0] - 2026-10-18

Minor. Guidance only; no topology, escalation-contract, capability-tier or §4 invariant changed.

- **Confirm-then-record.** A short section names `UNREPORTED` and the record-then-marker order as
  this repository's pattern and the failure direction it chose, with no new state word. A new
  record, `posting-lanes.md`, lists each posting lane as covered by a `concurrency:` group, covered
  by another claim, or uncovered with the reason overlap cannot do harm (#7672).

## [12.1.1] - 2026-10-17

Patch. Clarifies an existing rule; no topology, escalation-contract, capability-tier or §4
invariant changed.

- **Provider backoff (seam exit 8).** The cycle makes no further provider call, and the next try
  waits until the provider's reset (`x-ratelimit-reset`, or `retry-after` when sent), never a retry
  loop, matching `/work-items:work-loop`.

## [12.1.0] - 2026-10-16

Minor. Guidance only; no topology, escalation-contract, capability-tier or §4 invariant changed.

- **Scheduled reader (§8).** A new section maps each of the six rules the "Building effective
  agent automations" post gives for a scheduled reader to the repository mechanism that meets it,
  or to the issue that adds it (#7672, #7674, #7677, #7678, #7680, and #7234 for the review and
  intake lanes). It adds no checklist; the decisions live in
  `docs/upstream/claude-dev-building-effective-agent-automations.md`.

## [12.0.0] - 2026-10-12

Major. A topology change (§1): where a repository names `merge.agent-identity`, a lane not acting
as it stops and writes nothing. With none configured, no lane behaves differently.

- **Lane write identity (§1).** Unattended lanes write only under `merge.agent-identity`, a GitHub
  App installed on that repository alone, launched with its token as the only GitHub credential.
  At the start of every cycle the babysit and worker lanes read `pr-pipeline.yaml` from the
  target's default branch and run the merge gate's identity and credential rules and
  `lane-push.sh --check` (skipped by a babysit lane launched outside a checkout); a refusal, or an
  unreadable or unparsable config, means the lane writes nothing that cycle, telemetry and
  escalations included, and stops. A not-found config counts as
  absent only when the repository's contents root reads.
- **Lanes push only through `lane-push.sh` (§1).** No lane instruction runs a bare `git push`. The
  script builds the https URL from the repository and branch (or a pull request's head), scrubs
  every `GIT_*` variable, ignores global and system config, forces gh as the only credential
  helper and https as the only transport, refuses on local `url.*`, `include*`, `credential.*`,
  `http.*` and unsafe `remote.*` keys, sets `NETRC=/dev/null`, takes git and gh only at absolute
  paths, refuses a default branch other than a fork's own, and pushes only when gh's acting login is
  the identity. §1 lists every refusal. Named
  residuals: interactive sessions stay under the operator, and their label writes count as human
  provenance; a lane holds the operator's token for the rest of the cycle in which the config
  lands; whoever controls the lane host's gh or git binary, the script or the checkout's `.git`
  directory already runs code as the lane; a lane whose identity lacks workflow-file permission
  cannot push changes to workflow files (accepted).
- **Two push paths (§1).** The pull-request skill's `push-branch.sh`, which every babysit-prs push
  also goes through, keeps the operator's remote for interactive and attended pushes and, inside a
  lane (a GitHub App `[bot]` acting login), runs the identity preflight for the base repository
  and hands the push to `lane-push.sh` as the `merge.agent-identity` it configures, refusing when
  none is configured and refusing `--pr` for a fork head without `--dir`. Residuals R1-R6: two paths to maintain; the interactive path trusts the
  operator's git setup; a lane on an operator host with SSH keys reachable can push as the operator
  until lane hosts hold only the identity's credentials, and whether today's launcher strips
  `SSH_AUTH_SOCK` is an open question; the lane check is advisory; `NETRC` needs a libcurl that
  reads it; proxy and CA variables are not scrubbed (not verified).

## [11.0.1] - 2026-10-11

Patch. Wording only; no value, topology or invariant changed.

- **§4 lane-instance identity no longer names `first_drain_complete`.** The work-loop's first-drain
  period now ends on a person-applied label rather than a durable-state flag, so the examples of
  what a clobbered or reset block loses name the adaptive cap and streaks instead. Evidence: #7161.

## [11.0.0] - 2026-10-11

Major. The rate-limits binding (§6) changes what every lane does at the pause threshold.

- **Pausing is opt-in (§6).** The inlined floor's **Pause threshold** and **Drain-then-pause**
  bullets now pause only a lane whose session environment sets `LOOP_LANE_RATE_LIMIT_PAUSE=1`.
  Without it a lane at or above 95% keeps working at the same model, effort and review depth, and
  reports the window, its reset time and the options: continue, switch accounts, or opt in.
  Every inlined copy moved with the reader contract. Evidence: #7118.

## [10.3.0] - 2026-10-11

Minor. Guidance only; no topology, escalation-contract, capability-tier or §4 invariant changed.
This is the §Versioning new-model trigger firing for Claude Haiku 5.5.

- **`haiku` stays admissible nowhere, on new grounds (§3 Alias binding).** This supersedes the
  reason recorded in the 8.1.0 entry: on the Anthropic API `haiku` now resolves to a model with a 1M
  context window and a current knowledge cutoff, so those grounds no longer hold <!-- ai-slop-ignore: factual model spec, not assistant-frame disclaimer -->. The exclusion now
  rests on four grounds, each with a pointer and one shared recheck trigger: the reviewer floor,
  early stop and unverified completion, over-refusal, and the provider alias. The release figures
  are in `docs/upstream/haiku-5-5-launch.md`.
- **Re-dated records (§3).** The fixed-rules, alias-binding and known-gaps records were re-read
  against their pointers on 2026-10-10 with no drift; the alias-binding pointer moves to the models
  overview's renamed `compare-models` section.

## [10.2.0] - 2026-10-04

Minor. Guidance only; no topology, escalation-contract, capability-tier or §4 invariant changed.

- **The hold reaches the merge queue (Cross-lane PR hold, §7).** A merge-group run's `ci-status`
  now fails on a `do-not-merge` label on the queued PR, so the queue removes it. A label applied
  after that run's `ci-status` passed does not stop the merge, so **Hold a PR** adds a
  `dequeuePullRequest` command for a queued PR, run right after the label.

## [10.1.1] - 2026-10-04

Patch. Wording only; no value, topology or invariant changed.

- **The rate-limit contract file is the snapshot file (§6).** The README, the lane prompts and every
  inlined operable floor call `~/.claude/rate-limits/rate-limits.json` the snapshot file
  instead of the tee file, and the floor's first bullet is `Snapshot file (fixed path)`.

## [10.1.0] - 2026-10-03

Minor. Guidance only; no topology, escalation-contract, capability-tier or §4 invariant changed.

- **Rate-limit snapshot writer (§4, §6).** rate-limits's mod writes the snapshot file in
  interactive and headless sessions, so an unattended lane samples it; the status-line tee that
  wrote it only where a status line rendered is gone. A paused lane wakes on the mod's writes under
  its machine-wide write floor. Setting the guard's report mode with `--settings` is optional.
- **Account-switch read (§6).** The rule to read `.claude.json` directly stays; the reason that a
  headless-only machine never refreshes the snapshot is removed, because it no longer holds.

## [10.0.0] - 2026-10-02

Major. The §3 capability-tier roles change, which changes which model an unattended lane's
orchestrator runs on. No topology, escalation-contract, or §4 loop-layer invariant changed.

- **Orchestrator moves to the strong or frontier tier (§3).** The orchestrator runs on `opus` or
  `best` in the coordinator shape, no longer on the fast tier. Workers stay `opus`.
- **Fast tier narrowed (§3).** `sonnet` covers mechanical items an objective check backs and phases
  a plan routes `sonnet` as well-scoped; it no longer runs the orchestrator. The "context headroom"
  reason for binding it is removed.
- **Reviewer rule narrowed (§3).** A reviewer or verifier is never on a weaker model than the
  implementer it checks, recorded against the advisor capability rule and the cost page's
  failing-checker warning. The effort half is now labeled our judgment.

## [9.5.0] - 2026-10-01

Additive, minor. No topology, escalation-contract, tier-vocabulary, or §4 loop-layer invariant
changed.

- **Alias binding (§3).** The tier table names each tier's Claude Code alias. The dated
  alias-to-version table is removed: which model an alias resolves to is read live from Claude
  Code's model page.
- **Known gaps (§3).** The classifier-fallback gap now covers every tier, the fast tier included,
  and the usage-credit gap is kept. Both carry one pointer record.
- **Provider gap (§5).** The self-paced `/loop` shape is restated against the provider support the
  scheduled-tasks page now documents.
- **Recheck trigger.** Any new model on Claude Code's model page re-reads the §3 alias binding.
- **Reviewer floor (§3).** A reviewer or verifier is never weaker than the implementer in effort
  level as well as model tier.

## [9.4.0] - 2026-09-29

Additive, minor. Section 6 records that the account-identity resolution is built on all three
sides. No topology, escalation-contract, or tier-vocabulary change, and no §4 loop-layer invariant
changed: the account-switch rule lives in the §6 rate-limits floor.

- **Reader-side invalidation is built (§6).** Lanes read `.oauthAccount.emailAddress` directly from
  `.claude.json` while paused and drop a latched pause on an account change when the new account is
  below the pause threshold. The latched account is the account of the snapshot that tripped the
  pause. The obligation is a MUST in the guard's reader contract.
- **Unknown windows drop the latch too.** When no fresh tee snapshot attributes the new account, its
  windows are unknown, so the lane drops the latch and runs reactive-only, the outcome the staleness
  rule already gives unknown windows. This goes past dropping only when the new account is below
  the threshold.
- **Lane-floor re-audit is satisfied.** The floor block moved to every carrier together and the
  drift gate enforces it.
- **Known gap narrowed.** Unattributable switches (absent tee field, unreadable state file, a
  tripping snapshot with no `account.email`) remain.

## [9.3.1] - 2026-09-29

Patch, docs only. No topology, escalation-contract, tier-vocabulary, or loop-layer invariant changed.

- **Background-job launch mode no longer states a harness behavior.** The [9.3.0] bullet restated a
  harness claim that was never verified. The convention now states no launch-mode condition: it
  keeps the tracker marker as the escalation of record and the no-`EnterWorktree` rule, and points
  at the work-loop skill paragraph that owns the launch-mode text.

## [9.3.0] - 2026-09-28

Additive, minor. Documents background-job launch mode for the escalation record write; no topology,
escalation-contract, tier-vocabulary, or loop-layer invariant changed.

- **Escalation record write:** Background Claude Code jobs block Write to the shared checkout until
  `EnterWorktree`; loop lanes must not enter a worktree, so the record leg is lost while the tracker
  marker survives ([#4598](https://github.com/melodic-software/claude-code-plugins/issues/4598)).

## [9.2.0] - 2026-09-26

Additive, minor. New §7 documents how the attended operator steers a lane through GitHub state. No
topology, escalation-contract, tier-vocabulary or loop-layer invariant changed.

- **§7 gives the `gh` commands** to read a lane's telemetry, skip an issue (human-gated role label
  plus a plain operator comment), and hold a PR (`do-not-merge`, in §2's freshness, hold, explain
  order).
- **§7 states two gaps.** No GitHub state pauses or stops a lane: `paused_until` is lane-written
  liveness, and a hand-edited value trips the instance-collision stop. Stopping is
  `/claude-ops:lanes stop` on the lane's host.

## [9.1.0] - 2026-08-28

Additive, minor. §6 replaces an unbacked conformance claim with the name of a real check. No
topology, escalation-contract, tier-vocabulary or loop-layer invariant changed, and the inline-floor
rule itself is unchanged: what changes is that the rule is now enforced.

- **"Fleet audits check conformance per consumer" was false and is gone.** Nothing checked
  conformance. The repo's general copy-drift gate structurally cannot: it skips `SKILL.md` by
  basename, and it clusters copies by identical path-within-plugin, while the six surfaces inlining
  the floor sit at six unrelated paths.
- **§6 names `scripts/check-loop-lane-floor-drift.sh`.** It extracts the floor block from
  `plugins/rate-limits/reference/reader-contract.md` and compares it against an explicit
  registry: the three lane bodies, the `docs-hygiene` `extract-ssot` orchestrated mode, and the two
  launch-prompt templates under `prompts/loops/`. Prose copies match byte for byte; the blockquoted
  prompt templates are re-wrapped to a narrower column, so their registration compares the block
  after normalization, which strips blockquote markers, backticks and emphasis and flattens
  whitespace. Line breaks and markup are therefore free in that mode and every word is still
  asserted: bolding `10 minutes` or not is invisible, dropping `either` from the pause threshold is
  not. It runs as the `loop-lane-floor-drift-gate` CI lane with its own suite.
- **The registry is bounded by a repo-wide scan, not trusted on its own.** A gate that only ever
  looks where it is told cannot see the copy nobody told it about: a new lane inlines the floor, its
  author forgets the entry, the registered paths still agree, CI is green, and the next contract
  change strands that copy. That is the same blindness this gate exists for, one level up, and it
  is not hypothetical: the first report of this coupling named five copies and building the registry
  found six. The check therefore scans every tracked file for the floor's opening bullet and fails
  on a carrier its registry does not name. The registry is not replaced, because it carries each
  consumer's comparison mode.
- **A file holding the marker as data is excused by a list in the gate, never by anything it says
  about itself.** An in-file annotation was written first, on the shape `# lane-coverage-ok:` and
  `# silent-skip-ok:` use, and withdrawn before merge: those anchor to a syntactic site that bounds
  what they excuse, a file has none, so any file mentioning the token anywhere exempted its own
  floor copy. A real lane could inline the floor, apply it, name the token in a sentence, and drift
  unwatched. The exception list now lives in the check, is printed on every run including the
  passing one, and fails when an entry goes stale. §6 states the resulting guarantee as the carried
  set minus a finite reviewed exception list, rather than as an equality it does not have.
- **§6 stops restating a floor value in its own prose.** It named the 90%-of-either-window
  threshold while introducing the inline-floor rule, which put a seventh copy of that constant
  outside the block the check compares. The section now names the four items the floor fixes and
  restates none of their values.
- **The drift the missing check let through was reconciled elsewhere, twice, which is the argument.**
  Two uncoordinated de-slop shards rewrote punctuation inside the staleness bullet of all three lane
  bodies and touched neither the reader contract nor the other three copies. The lanes stayed
  identical to each other, which is the half a reviewer notices, while all three drifted from their
  source. This convention change was opened to reconcile that and gate it. While it was in review a
  whole-repo `extract-ssot` sweep found the same divergence by hashing the carriers and repaired it
  independently, choosing a colon where this branch had chosen a comma. Main's wording is adopted
  here unchanged: it landed first, it is already consistent across the owner and all six registered
  consumers, and re-imposing a second correct answer would be a third uncoordinated edit to the
  block. The floor's values, paths and thresholds never moved in any of these passes; what moved
  was punctuation nobody was watching, three times, which is what the check now prevents.

  Two of the six consumers are the blockquoted launch-prompt templates, so
  all six agree under this check's comparison, byte for byte for the four prose copies and
  after normalization for the two templates.

## [9.0.2] - 2026-08-28

Corrective, no topology, escalation, tier, or invariant change. §5's consumer table cites
`babysit-prs` by its public invocation instead of by a filesystem path into another plugin's tree.
The second half of the defect 9.0.1 closed, recorded open at the time and now closed with it.

- **The `babysit-loop` row linked `../../../plugins/source-control/skills/babysit-prs/SKILL.md`.**
  9.0.1 fixed the §4 telemetry-upsert citation and the sweep record that produced it noted this
  table cell as the same shape in the same file, needing its own pass. It is the same failure for
  the same reason: the link resolves only inside this marketplace checkout, and a lane running with
  `source-control` installed has no such path on disk.
  ADR 0018
  makes the plugin the encapsulation boundary for citation. The cell now reads "merge lane over
  `/source-control:babysit-prs`", which resolves for an installed reader and still names the skill
  the lane wraps. The table is still a live consumer list; nothing about the lane, its tier, or its
  escalation path changed.

## [9.0.1] - 2026-08-28

Corrective, no topology, escalation, tier, or invariant change. §4 cites the `@path`-as-body rule
by its public invocation instead of by a filesystem path into another plugin's tree.

- **A cross-plugin citation named a path, which an installed reader cannot resolve.** The
  telemetry-upsert paragraph pointed at
  `../../../plugins/claude-ops/skills/lanes/SKILL.md` for the "Never pass a body as an `@path`
  string" section. That link resolves only inside this marketplace checkout; a lane running with
  `claude-ops` installed has no such path on disk, and the rule the paragraph declares itself bound
  by was unreachable exactly where it binds. ADR
  0018 makes
  the plugin the encapsulation boundary for citation: name the public invocation, never a path into
  another plugin's private tree. The citation is now `/claude-ops:lanes` plus the same section name,
  which resolves for an installed reader and still locates the section for a reader in this
  checkout. Text and paragraph wrapping changed; the contract did not. Found by the whole-repo
  extract-ssot sweep.

## [9.0.0] - 2026-08-12

Major. §2 gains a **Cross-lane PR hold** subsection, a change to the escalation contract
(#1409). Tracker-item escalation and PR holding were one undifferentiated act; the 2026-07-25
incident showed the difference decides whether a hold lands. An escalating lane decided a PR must
not merge, drafted its explanation first, and applied `do-not-merge` ~30 minutes later, 3m20s **after** the
merge. The server-side enforcement (org-ruleset-required `do-not-merge` status check,
re-evaluated on `labeled`/`unlabeled`, no bypass actors) worked correctly on both sides of the
boundary; what no convention defined was when to engage it. The escalation ladder's softer rung
failed the same night from the same gap: a "do not merge this PR as written" PR comment held
nothing, because no gate reads comments.

- **`do-not-merge` is the only cross-lane hold; a PR comment is never one.** The label flips a
  SHA-bound required check; a comment obliges nothing.
- **Hold-then-explain, never explain-then-hold.** The label goes on the moment the hold is
  decided, before the escalation comment is drafted, since drafting time is exactly the window a
  merge-capable lane needs.
- **Freshness re-read before any hold action.** A hold decision drafted against a stale
  snapshot can target an already-merged PR and announce state that is minutes out of date.

## [8.1.0] - 2026-08-12

Additive, minor. §3 gains a **Current alias binding** subsection recording the capability-tier
re-audit for the Opus 5 / Fable 5 lineup (#1293). This is the §Versioning "new model release
re-audits the capability-tier table" trigger firing: both models shipped with no re-audit entry
here. The tier vocabulary, the fixed rules, and every invariant are unchanged; what lands is the
dated resolution the trigger exists to re-derive, expressed as aliases and never dated model IDs.

- **frontier → `best`, strong → `opus`, fast → `sonnet`; `haiku` admissible nowhere.** Sourced from
  live fetches of the model-config and models-overview pages on 2026-08-12. The two decisions the
  obvious binding would have gotten wrong: frontier binds the `best` alias rather than `fable`
  because `best` self-heals across Fable 5's availability preconditions while meaning exactly
  "most capable available"; and strong stays on `opus` despite Fable 5 outranking it, because
  Opus 5's reliable knowledge cutoff (May 2026) is four months fresher than Fable 5's (Jan 2026) <!-- ai-slop-ignore: factual model spec, not assistant-frame disclaimer -->
  and the implementer tier is where harness-knowledge freshness pays. Haiku 4.5 (200k context,
  Feb 2025 cutoff) fails the reviewer-never-weaker floor in every reachable pairing.
- **Two Fable 5 known gaps recorded with the binding:** safety-classifier automatic model fallback
  (most often in cybersecurity domains, the very work frontier unconditionally receives) is
  undetected by any lane today; and non-interactive Fable 5 requests bill usage credits without a
  consent prompt, the shape unattended lanes run in.

## [8.0.1] - 2026-08-05

Corrective, no topology, escalation, tier, or invariant change. §"Out-of-band notification seam"
replaces an enumeration of Remote Control's requirements with a pointer at the section that owns
them.

- **The `PushNotification` phone leg's inherited requirements were enumerated, and the enumeration
  under-covered its source.** The paragraph listed four conditions: a Pro, Max, Team, or Enterprise
  plan, a claude.ai login, a session talking directly to the Anthropic API, and accepted workspace
  trust. Its source, a `## Requirements` section, carries five bullets. **Feature-flag evaluation** had
  no counterpart at all: `DISABLE_TELEMETRY`, `DO_NOT_TRACK`,
  `CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC`, and `DISABLE_GROWTHBOOK` "each disable the
  feature-flag evaluation that Remote Control availability depends on". Two more under-covered:
  **API endpoint** also disables Remote Control when `ANTHROPIC_BASE_URL` "points at a host other
  than `api.anthropic.com`", a clause that bullet dates "As of v2.1.196"; and **Subscription** adds
  a Team/Enterprise precondition the bare plan list did not carry, an Owner enabling the Remote
  Control toggle. The enumeration is now a pointer at Requirements plus the page's mobile-push setup
  steps, keeping the flag family inline because this repo ships OTEL and hook-telemetry conventions
  and its readers are the population that sets those variables; a restated five-bullet list would
  re-drift, and the paragraph already cites the page. Stamp refreshed 2026-07-27 → 2026-08-04
  (<https://code.claude.com/docs/en/remote-control>, verified 2026-08-04).

## [8.0.0] - 2026-08-05

Adds the reviewed internal-bot trust signal to §1's C4/C5 floor trust test, designed and decided in
[melodic-software/claude-code-plugins#1525](https://github.com/melodic-software/claude-code-plugins/issues/1525)
(fixing
[#1520](https://github.com/melodic-software/claude-code-plugins/issues/1520)'s misclassification of
repository-owned automation identities). **Bump ambiguity:** a repository that never sets the key
sees byte-identical behavior, since unset fails closed to the empty set, which reads as additive
guidance and a **minor**; but the floor's trust test is part of §1's autonomy-ladder contract, and
this changes what the test accepts for every lane implementing the floor, which reads as a
**major**. Ratified major on 2.0.0's discriminator: a changed floor test is a changed obligation,
whatever its default resolves to.

- **The trust test gains a second positive arm (§1).** C5's provenance test classified every
  non-`OWNER`/`MEMBER` author as untrusted, but GitHub App bot identities are never org member
  accounts, so the org's own automation (which `work-classes.md` explicitly places in C2) was
  categorically C5 and ineligible at every rung. The floor now also accepts an author the target
  repository's own team-tracked config attests as a trusted internal bot: a recorded, reviewed
  trust grant naming exact bot identities, honored from the team-tracked layer only, fail-closed to
  the empty set when unset. The key, its grammar, and its composition rules are owned by the babysit
  lane's config reference (`babysit_loop_trusted_internal_bot_logins`), not restated here.
- **Nothing else widens.** The fork test is independent: a listed bot authoring from a
  cross-repository head is still C5; the dependency-manager merge hold wins on intersection; a trust
  match never establishes a work class, and the C4 diff veto, rung comparison, and every other
  withholding stand unchanged. The rejected alternatives are recorded in #1525's decision comment:
  ambient attestation via app installation (not a recorded config change, and wider than the
  identities the org vouches for), and reuse of a personal-scalar or repository-owner key.

## [7.0.1] - 2026-08-02

Corrective, no topology, escalation, tier, or invariant change. §"Launch surfaces" describes the
same launch surface with the label the official docs use for it.

- **`/loop` was called "built-in"; it is a bundled skill.** The official commands reference states
  "Most are built-in commands whose behavior is coded into the CLI" and marks `/loop` **[Skill]**,
  "a bundled skill"; the skills page adds that bundled skills are "prompt-based … Most built-in
  commands instead execute fixed logic directly", and that `/doctor` was "a built-in command rather
  than a bundled skill" before v2.1.205. The two labels name different things. The sentence now
  reads "a bundled skill needing no install", carrying the four-part record §Versioning's second
  recheck trigger obliges, namely basis, as-of date, and this file's existing
  `(<url>, verified <date>)` shape, and preserving the point the old wording was making: `/loop` needs no plugin, so it is
  the dependency-free launch surface against which the `claude-ops` `lanes` launcher is optional.

## [7.0.0] - 2026-07-30

Repartitions §4's telemetry binding from the lane **type** to the lane **instance**, resolving
[melodic-software/claude-code-plugins#1295](https://github.com/melodic-software/claude-code-plugins/issues/1295).
Tier ratified as **major** on 2.0.0's discriminator: it rewrites a loop-layer invariant every lane
body implements, and adds two more (instance identity, collision detection).

- **The telemetry marker now names the writer, not the lane (§4).** The marker was a fixed constant
  per lane, so two instances of one lane on one repository resolved the same sentinel and overwrote
  each other's durable state under last-writer-wins. The serious loss was `first_drain_complete`:
  one machine finishing a drain ended the earn-trust C3 ratification gate for every other machine,
  widening autonomy with no human ratification, a safety property failing open. The marker gains a
  lane-instance suffix (`<lane-marker>@<lane_instance>`), the lane-type marker becoming its prefix,
  and "exactly one comment" is restated as **one comment per writer identity**: N concurrent
  instances legitimately hold N comments on one telemetry item.
- **Lane-instance identity (§4, new invariant).** Resolved from launch config, defaulting to the
  sanitized lowercased hostname; stable across restarts, distinct across concurrent instances,
  charset-validated `^[a-z0-9][a-z0-9-]{0,31}$` inside each lane's own executable block rather than
  in prose alone, since the value is operator-supplied text interpolated into a shell string and a
  `jq` program.
- **Instance-collision detection (§4, new invariant).** The state block gains `lane_instance`,
  `writer_nonce`, `heartbeat_at`, and `paused_until`. A differing nonce over a stale block is the
  ordinary restart path (adopt and continue); a differing nonce over a *fresh* block means another
  live lane holds this id: write nothing, escalate per §2, stop cleanly. The staleness window is
  two hours, twice the one-hour `ScheduleWakeup` ceiling, so maximum idle backoff can never read as
  death. Detection runs before any write, so a collision degrades to a stopped lane rather than a
  clobbered `first_drain_complete`.
- **The `Lane telemetry: <lane>` title contract is deliberately untouched.** The drain-exit
  snapshot, the intake sweep, and the attention view all match lane infrastructure by that title;
  the marker was chosen as the partition key precisely so no title-matching consumer moves.
- **Migration is a deliberate reset.** No pre-existing comment matches an instance's new sentinel,
  neither the legacy un-suffixed `marker=<lane>` comments nor the improvised
  `<!-- work-items:telemetry lane=… instance=… -->` comments some lanes began posting in practice,
  so the first cycle after adoption posts a fresh block from defaults, including
  `first_drain_complete:false`. That fails closed and is intended; it produces one burst of
  ratification queue comments on the next drain. The legacy comment is never adopted, edited, or
  tombstoned by a lane: its marker names no writer, so no instance can prove it owns it, and a lane
  that adopted it would reintroduce the shared-comment clobber this change removes. Retiring it is
  an operator action; until then it reads as stale, and it is stale, because nothing is writing it.

## [6.0.1] - 2026-07-29

Corrective, no topology, escalation, tier, or invariant change. 6.0.0's usage-sample invariant is
clarified, not altered.

- **The one permitted readback (§4) named the wrong scope.** 6.0.0 permitted reading the previous
  sample back "for exactly one operation: subtracting its `five_hour_pct`", then forbade every other
  read. But the same invariant withholds a delta when the window rolled over, and deciding that
  requires comparing against the previous reading, a second read the text forbade, so no lane could
  satisfy both clauses. The permission is now scoped by **purpose** rather than by operation:
  deriving `five_hour_delta_pct`, covering the subtraction and the rollover comparison together. The
  measure-only guarantee is unchanged: the value still reaches no decision at any threshold.
- **Changelog version order corrected, and gated.** The `#1638` entry was authored against 3.1.0 and
  merged as `3.1.1` after 4.0.0 had already landed, leaving a version regression in a
  descending-order file. It is renumbered `4.0.1` and repositioned below 5.0.0, preserving both
  version order and the order entries actually shipped in. No wording in that entry changed. Nothing
  caught it because no gate read the *sequence*. `check-changelog-parity.sh` now has a
  `--check-order` mode, wired as a required check, covering convention changelogs as well as plugin
  ones.

## [6.0.0] - 2026-07-29

Adds the per-cycle usage sample to §4's loop-layer invariants, requested and scoped in
[melodic-software/claude-code-plugins#1651](https://github.com/melodic-software/claude-code-plugins/issues/1651).
Tier ratified as **major** on 2.0.0's discriminator: a new §4 loop-layer invariant is a new
obligation every loop-lane body must implement. That the recorded value drives no behavior does not
soften the tier: the *write* is the obligation. **Bump ambiguity:** a field no decision reads changes
no lane's behavior, and a purely additive telemetry key reads as additive guidance and a **minor**; but
§4 states loop-layer invariants, and this adds one every loop-lane body must carry, which reads as a
**major**. The attended `attend-queue` lane is unaffected: §4 binds loop lanes, and that lane holds
no durable-state block.

- **Per-cycle usage sample (§4).** No lane's spend was measured: the cycle budget counts cycles,
  the rate-limits floor's pause is a ceiling, and nothing recorded how much of the shared
  subscription windows a cycle consumed. Each loop lane now records a `usage_sample` in its #502
  durable state every cycle, holding the two window percentages the guard step (§6) **already read**
  that cycle plus the rise since the previous sample. The reading is in hand, so the invariant costs
  a write, not an observation. Whether the data supports acting on it is a later, separately decided
  question.
- **Measure-only, with exactly one permitted readback (§4).** Deriving the delta needs the previous
  cycle's percentage, and after context compaction the telemetry block is the only durable place it
  survives, so the invariant permits reading the previous sample back for exactly one purpose:
  deriving the new sample's `five_hour_delta_pct` from its `five_hour_pct` (the subtraction, and the
  rollover comparison deciding whether a delta is written at all). That derivation is the field's
  only permitted consumer. No other read is permitted, and the value never reaches a decision at any
  threshold, in a lane or in any gate a lane runs: not pacing, backoff, an adaptive or item cap, a
  merge rung, admission, escalation, a warning, or a pause.
- **The delta measures the preceding interval (§4).** The guard reading a lane copies is taken at
  cycle start, before that cycle's own work, so `at` is the cycle-start observation time and the
  delta is the rise between the previous cycle's reading and this one: it covers the interval
  *preceding* the cycle whose report carries it, and that cycle's own consumption lands in the next
  cycle's sample. The alternative, a post-execution reading, was rejected because it would be a
  second observation of the guard's tee that no lane's cycle shape performs, contradicting the
  invariant's own justification that the reading is already in hand.
- **Recorded caveats bound what the data can support.** The reading is a snapshot no fresher than
  the guard's staleness rule allows, from a machine-local, last-writer-wins tee that refreshes only
  while an interactive session renders a status line, so an unattended lane samples nothing, and an
  empty sample means unobserved rather than zero. The figures are **account-scope**, so the
  three-lane topology means concurrent lanes move the same windows and a per-cycle rise is one
  lane's own consumption only when that lane is the sole active session; and they are a percentage
  of a subscription window, not a token count, absent entirely for non-subscription auth. No lane
  claims a token count, because none is readable at a cycle boundary: the machine-readable token
  fields are current-context occupancy, not session totals. A machine-readable cumulative *cost*
  field does exist and is session-scoped, so it would attribute to a lane, but the guard's tee does
  not forward it, and widening the tee is a guard-side change this invariant deliberately does not
  make.
- **Upstream re-verification (§Versioning trigger 2).** This entry relies on the status-line stdin
  schema, so that claim was re-verified against its cited page and its stamp refreshed to
  **2026-07-28** (<https://code.claude.com/docs/en/statusline>). Confirmed unchanged:
  `rate_limits.{five_hour,seven_day}.used_percentage` is 0–100 and `resets_at` is Unix epoch
  seconds; `rate_limits` is present only for Claude.ai subscribers after the session's first API
  response, and each window may be independently absent. Confirmed still true, and the reason no
  token count is claimed: `context_window.total_input_tokens` / `total_output_tokens` are "token
  counts currently in the context window, from the most recent API response", cumulative session
  totals only before Claude Code v2.1.132. Also recorded, because it bounds a future phase rather
  than this one: `cost.total_cost_usd` is documented as the estimated session cost accumulated
  client-side, resetting on `/clear`, machine-readable and session-scoped, and therefore the
  deferred candidate for per-lane attribution once a guard-side change forwards it. No drift found.
  `rate-limits`'s reader contract carries its own 2026-07-23 stamp on the same page; it is
  unchanged by this entry and its refresh belongs to that plugin's own bump.

## [5.0.0] - 2026-07-29

Adds the per-lane consecutive-no-progress detector to §4's loop-layer invariants, requested and
scoped in
[melodic-software/claude-code-plugins#1648](https://github.com/melodic-software/claude-code-plugins/issues/1648).
Tier ratified as **major**: a new loop-layer invariant is a new obligation every unattended lane
body must implement, which is the discriminator 2.0.0 used. The minor reading, that a new
invariant is additive guidance because no existing invariant changes, was considered and not
taken.

- **No-progress detector (§4).** Every stall mechanism below the loop layer is per-PR or per-item,
  so a lane cycling with zero aggregate progress was invisible to itself. Each unattended lane now
  persists a `no_progress_streak` counter in its #502 durable state (absent = 0): a cycle with
  actionable work in the cycle-start snapshot and no lane-defined qualifying progress increments
  it, while an idle cycle, or one held, meaning the rate-limits floor (§6) barred the lane from
  claiming new work, which each lane's floor defines and which can outlive the pause window, leaves
  it unchanged, and any qualifying progress resets it. Reaching the stall
  threshold (default 3; lane-configurable) **escalates through §2's existing contract and keeps
  looping**, never a lane stop, no second channel, no new guardrail event class. At most one stall
  escalation per lane stays open at a time (author-matched dedup), and neither the stall escalation
  itself nor a lane's own repeat attempt at the same still-unresolved blocker ever counts as
  qualifying progress. The attended queue is exempt, its operator being present by definition.
- **Durable loop state (§4)** now lists the consecutive-no-progress counter among the persisted
  counters.

## [4.0.1] - 2026-07-29

Docs-only, no topology, escalation, tier, or invariant change: §Versioning's "Re-derivation
triggers" label becomes "Recheck triggers" and cites the
[upstream-drift convention](../upstream-drift/README.md) (#1638), the new owner of the
stamp-and-trigger discipline; the generic date-is-never-authority rationale moves there. Both
triggers stay unchanged; the recording policy aligns with the owner doc, so a firing that finds
drift lands here and a no-drift firing refreshes the claim's verification date only.

## [4.0.0] - 2026-07-27

Out-of-band escalation notification
([melodic-software/claude-code-plugins#1650](https://github.com/melodic-software/claude-code-plugins/issues/1650)).
A change to the escalation contract is a major bump per this file's own rule.

- **Escalation contract (§2), escalation record write.** Every escalation an autonomous lane
  files now also writes a local JSON escalation record at
  `.claude/lane-escalations/<UTC-stamp>-<item>-<lane>.json`, created with the Write tool (never a
  shell redirect, whose `Bash` event the seam's `Write` matcher never sees), one new file per
  NEWLY filed escalation, since suppression is the marker read a lane already performs before
  escalating, so a standing escalation re-encountered on a later cycle fires no second webhook. The
  record is written **immediately before** the marker comment, and the order is part of the
  contract: the two writes are not atomic, and this order fails toward a duplicate notification the
  next cycle re-files, where the reverse fails toward a standing marker that suppresses the record
  forever and loses the notification silently. The record is signal, not storage: the tracker item
  stays the single escalation of record. Keeping the record directory out of the working tree is a
  **lane-start preflight**, not a consumer obligation: a lane that finds the path unignored
  appends it to the clone's untracked `$(git rev-parse --git-common-dir)/info/exclude`, which
  repairs an existing consumer that upgraded without adding a tracked rule and alters nothing the
  repo tracks. A tracked `.gitignore` rule added through a repo's lane-enabling adoption change
  stays the durable form, and the preflight then no-ops.
- **Escalation contract (§2), out-of-band notification seam.** A consuming repo's own tracked
  `.claude/settings.json` may register a deterministic `PostToolUse` `type: "http"` hook on the
  record write, POSTing the hook JSON to a repo-chosen endpoint, with documented default shape,
  per-element grounding, and official-doc citations all in §2, verified 2026-07-27. The
  deterministic path carries no claude.ai subscription or Remote Control dependency.
  `PushNotification` and `slack`-plugin outbound are
  named as optional model-discretionary layers, never the deterministic leg. Fan-out depth on the
  one filed escalation, not a second escalation channel; degradation without a configured hook
  loses only the out-of-band leg. §2 also records the seam's egress (the POST body is the full
  hook input, session metadata included, consumer-opted by configuring the hook) and its
  silent-failure mode (empty-string env interpolation plus non-blocking non-2xx), with a
  wire-time verification step.

## [3.1.0] - 2026-07-27

Three convention notes recording distinctions and a boundary the contract already operated under,
plus one newly named gap. Tier is **minor**: no topology, escalation contract, or tier vocabulary
changes, and no consuming lane acquires an obligation. The §4 and §5 additions are descriptive:
they state what the loop layer already does, and add no invariant a lane must newly hold. **Bump
ambiguity:** §4 is headed "Every loop lane holds these" and this revision both adds a bolded
paragraph there and widens a stated bound, which reads as a change to a shared invariant and a
**major**; but correcting the *description* of a bound that already applied imposes nothing a lane
must newly hold, which reads as additive guidance and a **minor**.

- **Prompt-fresh versus session-persistent (§4).** A cycle re-sends the lane's prompt verbatim into
  the *same* session; "runs fresh every time" describes the prompt, never the context. Stated in one
  sentence anchored at `claude-ops` `lanes`, which owns the mechanism. Records that the carried-over
  context also *degrades*, because auto-compaction summarizes earlier history in place, so the note does
  not read as a promise that every turn survives. Prevents the conflation for any reader arriving
  from phrasing that describes only the prompt
  ([#1655](https://github.com/melodic-software/claude-code-plugins/issues/1655)).
- **Fixed-interval and self-paced launch shapes reconciled (§5).** A supplied interval becomes a
  cron schedule (jittered); an omitted one hands the delay to Claude, and `ScheduleWakeup` paces
  only the latter. A lane always omits the interval, because two §4 properties need the self-paced
  shape: idle backoff derives the next delay from what the cycle just observed, and a self-paced loop
  can end itself, which is how the drain shape's terminal state stops a lane cleanly. A fixed
  interval is the operator's shape for invoking a single-pass mechanic directly, where the interval
  chosen once is the whole cadence policy. Records which applies where; **neither mechanism
  changes**, and the adaptive cadence is not replaced
  ([#1656](https://github.com/melodic-software/claude-code-plugins/issues/1656)).
- **Self-pacing is a named provider-conditional gap (§5).** On Bedrock, Claude Platform on AWS,
  Google Cloud's Agent Platform, and Microsoft Foundry, an omitted interval runs on a fixed
  ten-minute schedule and `ScheduleWakeup` is unavailable, so a lane launched there loses both
  properties the self-paced shape supplies: idle backoff cannot lengthen the wake, and the lane
  cannot end itself, which strands a **drain** lane, undetected, on the deadlock §4's terminal state
  exists to prevent. Recorded as a gap rather than left as the unstated assumption the §5 note
  would otherwise carry, which is the treatment §6 already gives the single-account assumption.
- **The fresh-context review boundary is now an explicit decision (§3).** The requirement fires on
  the merge-authority exception's dispatch and deliberately not per cycle over ordinary loop output:
  independence substitutes for a *human decision*, and the ordinary path takes none, its
  correctness resting on deterministic gates that are unbiased by construction. States that a lane's
  conflict path is not a second instance, since the fresh conflict *worker* it dispatches holds a
  resolution role rather than ratifying a decision a human would otherwise make. Recorded with the
  condition that revisits it, so the absence reads as a chosen boundary rather than a gap discovered
  later ([#1658](https://github.com/melodic-software/claude-code-plugins/issues/1658)).

Per §Versioning's upstream-claim trigger, the `/loop` pacing claims this revision relies on were
re-verified against <https://code.claude.com/docs/en/scheduled-tasks> and
<https://code.claude.com/docs/en/tools-reference> on 2026-07-27 before writing, and the §4 and §5
dates are refreshed with the outcome. **No upstream drift:** every value the 2026-07-23 stamp
covered still holds, the `ScheduleWakeup` bounds, its end-of-iteration call site, its
non-operator-callability, and the seven-day expiry itself. The re-verification did change what this
document says, in two ways:

- **Two facts the prior stamp never recorded**, both now stated in §5: cron jitter, and the provider
  carve-out that turns an omitted interval into a fixed ten-minute schedule.
- **One claim the prior stamp scoped too narrowly**, now corrected in §4: the seven-day expiry was
  written as a property of the self-paced shape, where the source binds **both** launch shapes: a
  fixed-interval loop runs until stopped by hand or until the same seven days elapse. The bound
  never changed; only this document's statement of it was narrower than the source.

## [3.0.0] - 2026-07-25

Repo-owner-ratified addition of a single named, explicit-argument exception to the config-only merge
rung, requested and scoped in
[melodic-software/claude-code-plugins#1309](https://github.com/melodic-software/claude-code-plugins/issues/1309).
A change to the autonomy-ladder invariant is a major bump per this file's own rule.

- **Autonomy ladder.** An invocation whose own argument line explicitly types both the literal
  `autopilot` tier keyword and the dedicated raise argument `--merge c3-this-run` (each never
  inherited, never defaulted, never config-supplied, never model-composed on the caller's behalf)
  widens that single invocation's merge authority up
  to and including C3, in a repository that has already adopted the baseline rung. The raise token
  exists for this exception alone, and `autopilot` predates it as a merge-inert tier keyword, so a
  saved invocation or expanded template carrying the tier keyword alone acquires no merge
  authority. Persists nothing
  to config; is not a substitute for the recorded C3-autonomous config flip. **C4 (structural) and C5
  (untrusted-provenance) stay unconditionally human-gated**: no rung, config, or argument, including
  this one, ever reaches them, per the autonomy matrix's own "never promotes" cells. The exception
  lifts only the *raise* restriction: every other merge-dimension value still only selects a lower
  rung, and
  C5 is derived from the PR's own provenance rather than the linked item's recorded class, so a fork
  PR closing an internally-classified C2/C3 item is outside the exception.
- **Human blocking feedback, operator-parked items, and merge conflicts stay outside the dispatch.**
  A `CHANGES_REQUESTED` review, explicit human blocking language, or an unresolved inline human
  thread remains a stop-and-ask condition the exception does not amend. An item wearing the §2 role
  label *without* the machine escalation marker is operator-parked and belongs to the attended
  queue, so the label alone never authorizes a dispatch. Conflicts route to a lane's merge-only
  conflict path, never a rebase.
- **The floor reads the pull request, and the dispatch holds its lease.** C5 follows the code's
  provenance and C4 the diff's blast radius, both derived from the PR rather than the linked item's
  stamp, with a class/diff mismatch failing closed; a repository-owner allowlist never substitutes
  for the provenance test. The provenance test is mechanical: a cross-repository head,
  or an author the provider does not attest as an owner or member of the base repository, where an
  outside collaborator on a base-repository branch is external despite a same-repository head, and
  an unavailable signal fails closed to C5. The floor's verdict attaches to the exact head SHA it
  examined: any later push, the resolver's or the merge-capable worker's own, re-derives the
  verdict before any merge. The dispatch runs under the PR's own worker lease and resolves its
  capability tier through §3's binding, never a family alias fixed in a lane.
- **Capability tiers.** The explicit-`autopilot` exception's frontier-tier dispatch additionally
  requires context independence: no shared conversation history with whatever produced or previously
  reviewed the PR. A same-context or self-continuation dispatch does not satisfy the exception even at
  the frontier tier.

## [2.0.0] - 2026-07-24

Tier ratified as **major**. Both corrections touch a shared invariant: B4 replaces a stated
operating assumption every consuming lane inlines, and B6 alters the §Versioning trigger set that
governs when this contract must change at all. The narrower minor reading, that §6 is the guard
binding rather than a §4 loop-layer invariant and that a new trigger is additive guidance, was
considered and not taken. Each entry below records both cases.

- **Single-account-per-machine is reframed from invariant to known gap (§6).** The previous text
  said "operation assumes one account per machine", which was descriptive of how the guard happened
  to be built, and fail-**open** where the rest of the contract fail-closes. Same-machine account rotation
  is real operating practice, so the section now names the gap instead of asserting an assumption,
  and defers the account-identity design that resolves it to `TODO(#1218)`, which owns all three
  sides (writer-side identity field, reader-side invalidation of latched state, and the lane-floor
  re-audit a floor change obliges). `rate-limits` 0.2.0 drops its own duplicate copy and cites
  this section. **No lane obligation changes:** naming a gap removes false assurance without adding
  a requirement any lane body would have to inline, which is why the lane-floor fan-out belongs to
  the design issue and not here. **Bump ambiguity:** §6 is the rate-limits binding rather than
  a §4 loop-layer invariant, and this revision is now framing-only, which reads as additive guidance
  and a **minor**; but it still revises a stated operating premise every consuming lane inlines,
  which reads as a change to a shared invariant and a **major**.
- **Second re-derivation trigger (§Versioning).** Any change relying on an upstream-sourced claim
  now re-verifies that claim against its cited page first and refreshes its date. Previously only a
  new model release triggered re-derivation, so the upstream-sourced claims, `/loop` expiry,
  `ScheduleWakeup` bounds, alias semantics, and rate-limit windows, carried a dated stamp with no
  expiry, which reads as standing authority the longer it sits. **Bump ambiguity:** adding a trigger
  is additive guidance and a **minor**; but the §Versioning trigger set governs when this contract
  must change at all, so altering it changes the contract's own maintenance obligations, which reads
  as a **major**.

## [1.0.0] - 2026-07-23

Initial published contract. Lands before the second adopter, per the convention-registry rule: the
`work-items` `work-loop` / `attend-queue` skills and the `source-control` `babysit-loop` skill share
these concerns across two plugins.

- **Three-session topology.** The worker loop authors PRs (never merges), the babysit lane owns
  merges within the autonomy matrix's merge-policy column, and the attended queue holds judgment.
- **Autonomy ladder.** Human merge is the shipped default for all but gate-proven C2-mechanical
  PRs (a work-class test, not an authorship one: bot authorship alone never qualifies, and C3/C4/C5/
  unclassified stay human-gated); this default is the recorded baseline rung, and every higher rung
  is opt-in per repo through the matrix's recorded human-ratified config flip.
- **Escalation contract.** A `needs-human` role label resolved via `config.role_labels` plus a
  machine-marked discriminator comment; event classes owned by the autonomy guardrails.
- **Capability tiers.** Order-defined (frontier / strong / fast), never family names; runtime
  resolution by model alias only, Models API as the build/audit-time path; security-surface work
  routes to frontier always; weekly-cap specifics linked to the official support article, never
  restated.
- **Loop-layer invariants.** Stop shapes with a drain-terminal state; `#691` cycle budget restarts
  the session, never the loop; `#502` single edit-in-place telemetry comment with durable loop state;
  headless-config floor; seam exit 8 backoff-as-dirty; snapshot drain exit; subagent discipline
  preamble.
- **Launch surfaces.** `/loop` primary and dependency-free; `claude-ops` `lanes` a one-directional
  supporting launcher (#480), presence-gated with a `/loop` fallback.
- **Rate-limits binding.** Each lane inlines the operable pause floor and cites the guard
  reader contract for provenance; single-account-per-machine invariant; per-cycle guard-mode
  telemetry.

Live Claude Code surfaces (model aliases, `ScheduleWakeup` bounds, `/loop` self-pacing) verified
against current official documentation on 2026-07-23.
