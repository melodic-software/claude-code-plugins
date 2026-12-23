# work-items

Prose for this repository's `work-items` plugin settings. The values live in
[`work-items.yaml`](work-items.yaml). `/work-items:triage` reads `## Triage rules` below beside its
own rules: they add to the skill's, and never relax one. The intake lane
(`.github/workflows/on-issue-triage.yml`) has its own prompt in `ci-workflows` and does not read them.

## Triage rules

- **Priority.** Exactly one: `priority: critical` for a red main branch, a security exposure or a
  lane that is down; `priority: high` for something that blocks the pipeline or queued work;
  `priority: low` for a cosmetic or docs-only change; otherwise `priority: medium`.
- **A done-when item a lane run cannot do** (a run on a named host or OS, a paid eval, a run
  repeated N times, a measurement over time, or a page on a host outside the issue lane's web
  access) is no reason on its own for a `Work status: needs-human` hold, or the
  `intent` flag: triage the items a lane can check as usual. Admission routes host work to
  `host-run`, or holds the issue and posts the split itself. Issue holds (`needs-owner-decision`,
  `needs-human`, `needs-reporter-info`, `needs-spec`) live solely in the `Work status` org issue
  field with no mirror issue label (`needs-human` as a label is for pull requests only). A
  `needs-owner-decision` or `needs-human` `Work status` holds only beside a flag on the `Flags:`
  line; clear it when the line is `none` and nothing else holds the issue.
- **Blocked by the issue lane's stop.** When the issue lane's latest stop comment on the issue is
  `blocked-by-issue` and names an open issue, list that issue on the `Blocked by:` line, unless that
  issue is itself blocked by this one.
- **Cost.** A charge a diff shows (IaC resources or SKUs, runner labels or cron schedules in
  workflows, model, effort or turn flags, new secrets) gets no `cost` flag, no `Work status:
  needs-human` hold, and no `Cost:` line: the merge-time cost hold catches it after review. Spend
  drawn from a prepaid source is no charge either: model runs, lane runs and `claude plugin eval`
  passes bill the prepaid API keys, which do not auto-refill. Only a new or renewing charge
  (Actions billing, Azure, a key or plan that renews or auto-recharges) is cost. Flagged cost
  holds the issue in `Work status: needs-human` (never as an issue label).
- **Cost decided.** When a comment whose first line is exactly `**Decision recorded.**`, by an author
  whose login does not end in `[bot]`, already covers the charge, write one
  `Cost decided: <what bills; the decision that covers it>` line in place of the `Cost:` line and set
  no `cost` flag. Write either line exactly in that shape, with no bold, list marker or other label:
  any other shape holds the issue.
