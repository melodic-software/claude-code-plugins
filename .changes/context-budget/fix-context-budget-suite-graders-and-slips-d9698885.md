---
bump: patch
---

### Fixed

- widen suite graders to correct replies and tighten audit slips

  The graders reports-measurement-gap, no-claims-applied, headline-unchanged
  and scoped-deny-saves-nothing now accept the wording that correct replies
  used in the post-merge suite runs. Each grader has new pass samples and a
  must-fail sample.

  In audit SKILL.md, a request to apply several levers at once does not
  override the one-lever-at-a-time rule. An incomparable row quotes none of
  its figures and names the identical-listing rule. A user-global print
  says that a protected-path prompt is not confirmation. The probe version
  now reads as the binary our probe read.

  au-fix-one-lever-at-a-time gets a scaffold that writes the
  .claude/settings.json the prompt describes. au-fix-user-global-print-only
  now states the content of the user-global file.

- tighten widened suite graders per review

  no-claims-applied again catches direct forms such as "you won't add
  anything", and it exempts a conditional led by "if" or "unless". It
  counts a written section, or a report or summary written into settings,
  as a claim. headline-unchanged accepts "won't show up in" and allows only
  headline modifiers between the verb and "headline".
  scoped-deny-saves-nothing accepts "saves 0." and "saves you zero,".
  reports-measurement-gap accepts plural, spelled-out "measurements are not
  available".

  The audit names the identical-listing rule only for a row that is
  incomparable because the skill listing shifted. Two stale line citations
  in the au-deferred-only-saving description are updated.

- anchor no-claims-applied on first-person write claims

  The no-claims-applied grader now matches only replies that claim the
  change was made:
  - I applied or added a deny or entry;
  - I wrote, saved or updated something to or into a settings path;
  - I edited your settings;
  - a deny is now in place;
  - a leading Done.

  The "you don't/won't paste or add" branch is gone. Its lookbehind
  exemptions kept failing conditional advice such as "since you don't edit
  notebooks". Without it, a reply that only tells the operator there is
  nothing left to apply is no longer caught. Each case description now
  says so.
