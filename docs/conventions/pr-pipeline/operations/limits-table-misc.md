# Limits: table misc

| Key | Default | What it sets |
|---|---|---|
| `lane-level` | 2, 4, 3, 2, `[lanes-app]`, `true`, `CLAUDE_LANE_LEVEL`, 150 | The adaptive lane level L (owner decision Q111): `floor`, `ceiling`, `default`, `clean-windows` and `pools` for `decide()` in `.github/scripts/lib/lane-level.mjs`, whose truth table is `lane-level.vectors.json` beside it. `shadow` (default `true`), `variable` (default `CLAUDE_LANE_LEVEL`, must end in `_LANE_LEVEL`) and `valid-minutes` (default 150, 60 to 1440) govern publish and read: work-unblock's hourly `publish-lane-level` job publishes L as `<level>@<valid-until>` in `variable`, and pick-slot and label-unblocked read it through `.github/scripts/lib/lane-level-value.mjs` (empty, expired or malformed reads as `default`, clamped to `floor` and `ceiling`). While `shadow` is set the job mints no token and writes nothing, `SLOTS` stays `default`, and both log the level they would use. Each window L steps up 1 after `clean-windows` windows in a row that each had demand (runs waiting, or every slot running) and no limit signal, when every pool in `pools` fits: peak used, as a share of the pool's header limit, times (L+1)/L at most `api.<pool>.plan`. A window where a pool has `api.<pool>.writer-pause` of its header's limit left or less resets the streak. Any limit signal the lanes App's own calls meet (403, 429, a secondary-limit or GraphQL rate-limit error, `retry-after`) halves L, rounded down, to no less than `floor`, and blocks a step up until the reset it names. A breaker trip is not a signal: it mostly reflects GITHUB_TOKEN spend, which pacing controls, and the breaker stays the backstop. Missing readings or demand hold L and the streak; a missing or malformed previous level reads as `default`, and every level is clamped to `floor` and `ceiling`. A `floor` above the `ceiling`, as set or defaulted, is rejected. An `api` pool field left unset reads from `rate-limits.json`, as the rate guard reads it. `.github/scripts/lib/lane-level-replay.mjs` replays the rule over the hub's recorded history. |

report-outcome and the work-unblock sweep read them from resolve-config's output;
pr-dispatch-feedback, pr-unblock-dispatch and work-resolve-issue's WIP cap check resolve the base
config themselves. A config the resolver refuses fails the two dispatchers before any dispatch;
the WIP cap check holds the run ([WIP cap](wip-cap-thresholds.md)). This repository's values are in
[`pr-pipeline.yaml`](../../pr-pipeline.yaml) (`limits` and `wip`).

In pr-merge, a rate limit that stops any of `dispatch-post-merge-runs`'s GitHub calls (its post-merge
check, its full-run dispatch or its re-run) fails that job red and goes to the `merge` and
`enable-auto-merge` jobs as its `rate-limited` output, naming the pool and the reset. Each of them
then ends red at its first step and sends nothing to GitHub. This holds for any pool and for the
rest of that run, even once the reset has passed: a run is short and the next scheduled run starts
the sweep again, so stopping is safe and costs at most one sweep.

The merge job's candidate listing goes through `.github/scripts/pr-merge/retry-call.bash` with
`--read`: at most three tries, waiting out a recorded rate stop or a capped, fully jittered backoff,
within 60 s of waits in all. Without `--read` a command runs once, so a write is never repeated.
Each try reads the open pull requests through GraphQL, 100 a page with the open count on each
page, and passes only when every page's count agrees and the listing holds that many. A listing
with more than 10 pages (1000 pull requests) is cut short, and another try reads the same, so it is
not tried again and is unknown at once. The trusted actors' pull requests are kept by numeric
account id (`User.databaseId` or `Bot.databaseId` against trusted-actors.json's `id`), so a renamed
account still matches; the lanes App and Dependabot are kept by their own switches. A listing still unknown ends the
step green with a `::notice::` hold: every step that needs the listing waits on the step's `listed`
output, so the job lists, gates, merges, files, dequeues, re-fires and clears nothing, and the next
scheduled run lists again. A failed read, a past-budget rate stop and a full listing leave this job
green. The re-fire and escalation-clear steps wait on `listed` too.

A held run still does two things. It writes the `pr-merge-summary` artifact with `listing_held`,
`listing_held_reason` and no verdicts, so readers can aggregate holds and signal 12 can count them.
And it writes the sweep cost line, ending `listing-held=true`. `Record a failed lane merge` waits on
`listed` like the check before it, so a failed lane merge is recorded, and the lane's merge-queue
entries dequeued, by the next run that lists.
