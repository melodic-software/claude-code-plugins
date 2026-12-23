# Rate-limits binding: contract

Every adopting lane consumes the shared subscription rate-limit windows ([capability-rate-windows.md](capability-rate-windows.md)). An installed plugin cannot
read a sibling plugin's files or this repo's `docs/` at runtime, so each consuming lane body
**inlines the operable floor**, the fixed snapshot-file path, the pause threshold, the staleness rule,
and drain-then-pause, and cites the guard's reader contract for provenance only. This section names
those four items and deliberately restates none of their values: a number written here would be
one more copy, outside the block the named check in this spoke compares.
That reader contract is
[`plugins/rate-limits/reference/reader-contract.md`](../../../plugins/rate-limits/reference/reader-contract.md),
shipped with the `rate-limits` plugin. This convention records the inline-floor rule so the
values stay byte-identical across lanes and to that contract's own floor block.

**Who writes the file, and what wakes a paused lane.** rate-limits's mod writes the fixed-path
file in interactive and headless sessions alike. A paused lane's Monitor on that file wakes on the
mod's writes, and a machine-wide write floor bounds them: a reading whose whole-point percentages
have not moved is rewritten no sooner than the floor interval after the file's last write, whichever
session on the machine wrote it, while a whole-point move writes at once, so a lane's own turn that
moves a window can wake it once.
A lane may set the guard's report mode with `--settings`; this is optional.

**Pausing is opt-in.** By default a lane never pauses, slows, or stops on a window reading, and a
reading never lowers its model, effort, or review depth: at the pause threshold it keeps working
and reports the window, its percentage and reset time, and the operator's options, as the floor's
**Drain-then-pause** bullet words them. An operator who wants drain-then-pause sets the floor's
opt-in variable in the lane session's environment, for example through an `env` entry in
`--settings` at launch. The rest of the floor (pause end, Monitor, account switch, latch) applies
only to an opted-in lane. Reactive-only backoff on a rate-limit error the session itself hits is
unchanged, since there the API is refusing and no lane is choosing to stop. A default pause would stop every
lane at the threshold and lead sessions to treat a usage reading as a reason to stop or to ration
quality.

**An account switch is the operator's act.** A lane never performs or scripts one. The
[claude-code-account-rotation](https://github.com/melodic-software/claude-code-account-rotation)
tool switches only on a human click, and its README lists running the loop lanes while rotating as
outside its first version: a lane whose operator switches accounts relies on the floor's
**Account switch** rule and the known gaps in [rate-limits-binding-gaps.md](rate-limits-binding-gaps.md).

**The two rules that bind only a paused lane are not inlined.** The Monitor and account-switch rules
sit in the reader contract below the floor block and in `lib/paused-wait.md`, whose synced copies the
lanes read while paused. The launch-prompt template has no file beside it, so it carries both.

**A named check enforces the rule.** `scripts/check-loop-lane-floor-drift.sh` extracts the floor
block from the reader contract and compares it against an explicit registry of every surface that
inlines it (and the paused-only block against `lib/paused-wait.md` and the prompt template): the three lane bodies, the `docs-hygiene` `extract-ssot` orchestrated mode, the
`source-control` `pull-request` watch handoff, and the launch-prompt template
`prompts/loops/parked-decisions-prompt.md`. The five prose copies must match byte for byte; the
prompt template carries the floor inside a blockquote re-wrapped to a narrower column, so its
registration compares the block after normalization. Normalization strips blockquote markers,
backticks and emphasis, and flattens whitespace runs, so **line breaks and markup are free in that
mode while every word is still asserted**: bolding `10 minutes` or not is invisible to the check,
dropping `either` from the pause threshold or weakening `must` to `may` is not. The check
runs in CI as the `loop-lane-floor-drift-gate` lane, with its own suite
`scripts/check-loop-lane-floor-drift.test.sh`.

**What gets checked comes from the tracked files, not from the registry.** Before comparing anything, the
check scans every tracked file for the floor's opening bullet and fails on any carrier its registry
does not name. That is what keeps registration from being optional: a new lane that inlines the
floor and forgets the entry turns the lane red on the pull request that adds it, rather than passing
green and going stale at the next contract change. The registry stays because it carries each
consumer's comparison mode, which no scan can infer; the scan bounds the registry.
