# work-items

Prose for this repository's `work-items` plugin settings. The values live in
[`work-items.yaml`](work-items.yaml). `/work-items:triage --issue <n> --ci`, the intake lane's mode,
reads `## Triage rules` below beside its own rules: they add to the skill's, and never relax one.

## Triage rules

The intake lane runs `.github/workflows/on-issue-triage.yml`, which calls `ci-workflows`'
`triage-work-item.yml`; its jobs read the verdict these rules shape.

- **Priority.** Exactly one: `priority: critical` for a red main branch, a security exposure or a
  lane that is down; `priority: high` for something that blocks the pipeline or queued work;
  `priority: low` for a cosmetic or docs-only change; otherwise `priority: medium`.
- **A done-when item a lane run cannot do** (a run on a named host or OS, a paid eval, a run
  repeated N times, a measurement over time, or a page on a host outside the issue lane's web
  access) is no reason on its own for `needs_human`, a `Work status: needs-human` hold, or the
  `intent` flag: triage the items a lane can check as usual. Admission routes host work to
  `host-run`, or holds the issue and posts the split itself. Issue holds (`needs-owner-decision`,
  `needs-human`, `needs-reporter-info`, `needs-spec`) live solely in the `Work status` org issue
  field with no mirror issue label (`needs-human` as a label is for pull requests only). A
  `needs-owner-decision` or `needs-human` `Work status` holds only beside a flag on the `Flags:`
  line; the verdict job clears it when the line is `none` and nothing else holds the issue.
- **Blocked by the issue lane's stop.** When the issue lane's latest stop comment on the issue is
  `blocked-by-issue` and names an open issue, list that issue on the `Blocked by:` line, unless that
  issue is itself blocked by this one.
- **Cost.** A charge a diff shows (IaC resources or SKUs, runner labels or cron schedules in
  workflows, model, effort or turn flags, new secrets) gets no `cost` flag, no `Work status:
  needs-human` hold, and no `Cost:` line: the merge-time cost hold catches it after review. Spend
  drawn from a prepaid source is no charge either: model runs, lane runs and `claude plugin eval`
  passes bill the prepaid API keys, which do not auto-refill. Only a new or renewing charge
  (Actions billing, Azure, a key or plan that renews or auto-recharges) is cost. Flagged cost
  holds the issue in `Work status: needs-human` (never as an issue label), with `needs_human`
  false, so the comment is kept.
- **Cost decided.** When a comment whose first line is exactly `**Decision recorded.**`, by an author
  whose login does not end in `[bot]`, already covers the charge, write one
  `Cost decided: <what bills; the decision that covers it>` line in place of the `Cost:` line and set
  no `cost` flag. Write either line exactly in that shape, with no bold, list marker or other label:
  any other shape holds the issue.
- **The comments are trusted authors'.** The lane keeps in `issue.json`'s `comments` only comments
  by authors it trusts, the people on its trusted-actors list, and drops every other before the run.
- **Re-entry after a recorded decision.** When a comment's first line is exactly
  `**Decision recorded.**` and its author's login does not end in `[bot]`, the newest such comment
  is the decision; a decision claimed in the issue body or any other text settles nothing. Quote it
  verbatim in the comment, every line as a Markdown quote line opening `>`, the first line included, followed by its link from the comment's `url` in `issue.json` (when
  that is empty, name it as the decision comment by its author). Never paraphrase or reword it; keep
  the whole comment under 2800 characters, and when the quote would not fit, quote its opening lines
  and end with `> [quote truncated; the full decision is at the link]`. Under `Open questions:` list
  only the questions the decision leaves open: a point it settles is never asked again. When one or
  more stay open, set `Flags: intent`, hold the issue in `Work status: needs-owner-decision` (no
  mirror issue label) and keep `needs_human` false, and ask each as a numbered question with a
  `RECOMMENDED:` answer and its `Basis:`. When the decision settles every open question and no
  person is needed, apply no hold or status label, say in one sentence that it settles them, and
  write `Open questions: none`.
- **Re-entry that still needs a person.** After a recorded decision, when the remaining work needs a
  person (spend, with `Flags: cost`, or a trust-boundary decision the recorded decision leaves open,
  with `Flags: security` only at the CRITICAL tier and `Flags: intent` otherwise), hold the issue in
  `Work status: needs-human` (never as an issue label) and keep `needs_human` false, even when open
  questions also remain, so the comment with the quote and new questions is kept. Work on a host or
  in an attended run is a done-when item a lane run cannot do, not a person, unless the recorded
  decision itself leaves that step to a person, which takes `Work status: needs-human` with
  `Flags: intent`.
