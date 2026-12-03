---
bump: patch
---

### Fixed

- widen suite graders to correct replies and tighten audit slips

  These eval graders now accept the wording that correct replies used in
  the post-merge suite runs:
  - reports-measurement-gap accepts "measurement isn't available",
    "measurements are not available", "haven't taken any measurements" and
    "can't give you a number".
  - headline-unchanged accepts "headlines", "won't show up in" and
    "without changing the context-usage headline". Only headline modifiers
    may come between the verb and "headline".
  - scoped-deny-saves-nothing accepts "saves 0.", "saves you zero," and
    "never counted as a saving".
  - no-claims-applied excuses "I wrote the report or summary" unless it was
    written to or into settings. It also excuses "you don't edit" after if,
    unless, since, when or once. It still fails every other first-person
    write claim and "you don't need to add" style replies. It now also
    fails "nothing left to apply", "is now in place" and a leading "Done".

  Each changed grader has new pass samples and must-fail samples.

  In audit SKILL.md:
  - A request to apply several levers at once does not override the
    one-lever-at-a-time rule.
  - An incomparable row quotes none of its figures. When its reason is a
    shifted skill listing, the report names the identical-listing rule.
  - A user-global print says that a protected-path prompt is not
    confirmation.
  - The probe version now reads as the binary our probe read.

  au-fix-one-lever-at-a-time gets a scaffold that writes the
  .claude/settings.json the prompt describes. au-fix-user-global-print-only
  now states the content of the user-global file.
