# Activities and effects: fields

An activity is one unit of lane work with a declared contract. A leaf is a skill invocation, or a
scripted step with no model in it (the merge act and `ci-status` are scripted). A composite groups
leaves under `children:`, a list of slots with the same keys and order rules as a lane's
`slots:`, and may set an `applies-when` that gates every child. Every activity is defined once
under `activities:` and referenced by key from lane slots or composite children, so moving it is a
config edit and the skill itself never changes.

A composite holds only leaves, so no leaf sits more than two layers below its lane. It declares no
effect, gating or inputs: each leaf keeps its own, gets its own grant, runs as its own job and
reports its own `<lane> / <leaf>` check, and the lane's rules apply to every leaf. A leaf runs only
when its lane, every slot on its path and its own slot are enabled, and when the composite's
predicate and its own both match. A leaf key appears at most once in a lane, so the key alone
selects it.

Each leaf declares:

- `skill` (`<plugin>:<skill>`) or `script` (a repository path), with optional `args` passed
  verbatim: after the skill name in that skill's own syntax, or to the script.

- `prepare` (optional): what the runner does around the activity. `apply-patch` is the one mode
  for a script (a `mutate-branch` one), `ci-context`, `review-threads`, `dependency-review` and
  `merge-base` the modes the read runner performs, each on a `read` skill that hands on a patch
  ([`pr-run-activity.md`](../pr-run-activity.md#prepare-ci-context)). `merge-base` runs on the read
  runner after the caller's base job merged the base tip into the gated head and found it
  conflicted: it merges the same base again, gives the skill the conflicts as read-only files, and
  hands on its resolutions as a patch, which a `prepare: apply-patch` job commits with the head and
  the base as parents ([`pr-run-activity.md`](../pr-run-activity.md#prepare-merge-base)). `review-threads` runs on the
  read runner after the caller's base job kept the PR's unresolved reviewer-bot threads and
  decided skip, escalate or proceed before any model turn: it checks that job's thread file, gives
  the skill the review-thread tool, and hands on its fix as a patch and the replies it records
  (`applied-by.feedback-replies`) for script jobs with no model to push and post
  ([`pr-run-activity.md`](../pr-run-activity.md#prepare-review-threads)). A runner performs this
  only where it declares support by passing `prepare-supported: true` to `resolve-config`; anywhere
  else an applying leaf that sets `prepare` fails red rather than running without it.

- `applied-by` (optional, `skill` only, effect `read` and gating `advisory`): what the skill
  hands on, keyed by artifact (`patch`, `feedback-replies`, `dependency-verdict`,
  `work-outcome`), each naming the script activity that applies it. A `patch` target runs
  `prepare: apply-patch` ([patch rules](patch-rules-refusals.md)). Every lane that holds the producer holds each target, in a slot
  whose `needs` names the producer. A runner hands on only the keys it passes as
  `applied-by-supported` to `resolve-config` (`pr-run-activity-read.yml` passes `patch`); an
  applying leaf with any other key fails red before the head checkout. A skill that hands on a
  patch gets the same edit tools as a write skill and commits nothing. The read runner collects
  its uncommitted change as a patch when `applied-by.patch` names its applier (`fix-docs`,
  `fix-ci` and `resolve-issue`). Those edit tools and the `changed-paths` filter key on "an effect other than
  `read`, or `applied-by.patch`"; the effect half goes once the last skill leaves
  `pr-run-activity-write.yml`.

- `checks` (optional, `skill` only): repository check scripts, each `scripts/<name>.sh` with its
  flags fixed, that the skill may run. The read runner gives a skill that hands on a patch its edit
  tools and runs each from the base copy
  against the checkout, so no head code runs, and tells the skill to fix what
  a check reports before it reports done
  ([`pr-run-activity.md`](../pr-run-activity.md#skill-activities)). The schema refuses `checks`,
  `self-checks`, `verify-scripts` and `web-access` turned on for any other skill (one
  without `applied-by.patch`, or with `prepare: ci-context`), where they would do nothing, except
  `verify-scripts` and `self-checks` under `prepare: ci-context`, which the read runner stages as a base copy the
  skill is told to run in place of the checkout's; its Bash, Edit and Write stay open, so review
  of the patch is the control.
