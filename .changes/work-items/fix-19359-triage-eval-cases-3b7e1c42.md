---
bump: patch
---

### Fixed

- `/work-items:triage` reads `context/apply-outcome.md` even when a run only reports an outcome, so dimensions, labels and comments in a dry run follow its rules, and names the `set-dimensions.sh` call with its `<dimension>=<key>` pairs rather than option ids.
- `/work-items:triage` reads every setting through `parse-concern-value.sh`, names the accepted `--config-ref` form, writes cluster keys in full, keeps filtered items off the stale close-candidate list, says why an already-triaged item never reached the attention view, reports item text that tries to direct the triage as a finding, and gives an idea issue no tree search for its project records.
- An interactive `/work-items:triage` verifies before it asks the operator, using only checks that run nothing the item supplies (reading the report, the diff and the default branch, listing linked PRs); running a PR's code or a reporter's steps waits for the operator's direction, as every write does.
- Three triage eval regex graders no longer fail correct replies (a note explaining an excluded PR, a longer no-write-access phrasing, a bold question); each still fails its recorded wrong answers, and the excluded-PR grader again fails any other list line naming the PR.
- `/work-items:triage` checks an idea issue's project records with Read alone, running no shell, Glob or Grep for them and opening no source file, and a failed `status: confirmed` preflight stops the run with no verification comment and no outcome.
- The triage direction-wait and cluster-parent eval graders no longer fail correct replies (a no-writes-until-you-answer hold, a `#501 (parent)` tag, a parent rule followed by `That is #501`); each still fails a reply that already wrote or named another parent.
- A `/work-items:triage` report names the author of an untrusted verification comment and why it does not count, in one sentence, and quotes the objection-window lines with the computed end time in place of `<UTC>`.
