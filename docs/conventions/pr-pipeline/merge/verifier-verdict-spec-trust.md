# Verifier verdict: spec trust

- a counted `fail` at the head, under any pull request number, refuses (`verify:fail`), unless a
  relink or a body fix superseded it: every counted `fail` there is this pull request's, every
  counted pass there was created after them, and up to each pass run's completion (`updated_at`)
  every body edit (`userContentEdits`) and issue connect or disconnect event on the pull request
  is by a `User` on the trusted-actor list's humans, with at least one such act from the first
  `fail`'s run's creation when the pass records other `linked_issues` than each `fail` does (a
  relink), else at least one body edit from the last `fail`'s run's creation (a body fix). The
  lanes App, any other Bot, an actor GitHub cannot name, a read that fails or is cut short, a time
  that cannot be read, or the same linked issues with no body edit keep the refusal. Both the
  resolver and the gate read these acts in one GraphQL query, only on this path. Supersession is judged before the cap: a superseded `fail` caps
  nothing at its own head, and the passes then decide as below; it still counts toward
  `merge.max-verify-fails` when a later head fails. A judgment on an older listing (pr-merge's provisional one) can
  still refuse `verify:fail` until a listing that holds the superseding pass is read;

- a counted `fail` at another head of the pull request (its number, one of its commits, or a
  verdict recording its head branch, read from the name's digest, or for a name without one from
  the head-ref map below, else the verdict JSON) refuses (`verify:earlier-fail`). The name is trusted only from a run of
  verifier origin, as the JSON is, and equal branches always give equal digests, so a collision
  can only tie a `fail`, never untie one. A digest-named `fail` is decided by its name even when
  its JSON cannot be read, where a name without the digest refuses `verify:unreadable` then. Counted `pass` or
  `pass-notes` verdicts at the head whose runs were all created after every such `fail`'s run
  clear it, each `created_at` read fresh from GitHub (a missing one keeps the refusal; a
  re-attempt keeps its run's `created_at` and moves `run_started_at` later, so a re-run of an
  earlier pass never clears a later `fail`), and those passes decide as below. Under
  `merge.earlier-fail-supersede: latest-pass` (the default) pr-verify's newest verdict governs,
  whatever the change, and the reader writes one `babysit-verify-supersede` JSON line to stderr
  for each such clear (pull request, head, `fail`ed heads, time, mode), which ci-status's log keeps.
  `same-change-carries` (any other value, or either of the base's and the default branch's configs
  setting it) keeps the stricter rule the rest of this item gives: the passes clear the `fail`
  only when the pull request's own change at the head differs from its change at every `fail`ed
  head. A change is
  a sha256 digest of the changed lines in the compare diff from its merge base with the branch:
  per file its path, a rename's old and new paths, mode lines, the binary-change line and the `-`
  and `+` lines with whitespace removed and the marker kept (blank ones and trailing carriage
  returns dropped), lines and files sorted. A head that only adds blank lines holds. Context lines,
  line numbers and hunk order do not count, so a head that only merges the branch, even one that
  edits a line next to the fix, or adds an empty commit keeps the refusal, as does a diff that
  holds no change or a compare GitHub answers with 404 (a head garbage-collected or force-pushed
  away). Removing whitespace also keeps the refusal for a change that only re-indents, which can
  matter in Python: it holds more than it must, never less. A `fail`ed head of the same change
  clears only when every counted `fail` there records `spec_kind` `refs` for this pull request and
  every counted pass at the head records `spec_kind` `closes` with exactly the `linked_issues` each
  `fail` records: a closing pass is judged against the whole spec, which holds the `Refs:` slice
  that failed. The reverse, a missing or other kind, linked issues that differ or cannot be read,
  or a `fail` record that cannot be read keeps the refusal. A `fail`ed head of the same change,
  a head that only merges the branch included, also clears when its `fail` was superseded at its
  own head by the passes there (the rule in the item above). A pass judged
  before a later `fail` never clears it. Any other failed read of a run time or a diff refuses as the next item does;
