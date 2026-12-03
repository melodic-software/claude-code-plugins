# Per-repository profile: classification

- **Is a classification source present, and how many items carry one?** This
  count is informational: the merge partition is by rung, no rung reads a
  `work-class:` label, and the `provenance: untrusted` hold is the one class
  hold, per `babysit-loop`. The count tells the operator how many items carry a
  class record and how many carry only a body trailer they can label from.
  Count labels and trailers as **separate** figures, never their union.

  Match the **canonical grammar**, not a loose substring. The vocabulary is
  C1–C5, so `C[0-9]` also counts a stray `Work-class: C9`, and a bare
  `work-class` label test counts an unrelated `work-class: pending`. Both
  inflate the figures the operator reads. Anchor the trailer
  to line start and compare labels against the four strings `gh label list`
  actually returned. Substitute them into `VALID` below:

  <!-- spellchecker:off --><!-- `labelled` is this jq program's own function name -->
  ```bash
  gh label list --limit 200 | grep -i work-class
  # Substitute the four strings the command above actually returned.
  VALID='["work-class: read-only","work-class: mechanical","work-class: scoped",
          "work-class: structural"]'
  LIMIT=500
  gh issue list --label "$ROLE" --limit "$LIMIT" --json number,body,labels \
    | jq --argjson valid "$VALID" --argjson limit "$LIMIT" '
        def labelled: any(.labels[].name; . as $n | $valid | index($n));
        def trailered: (.body | test("(^|\\n)Work-class: C[1-5]( |\\r|\\n|$)"));
        {fetched: length,
         truncated: (length >= $limit),
         classified: [.[] | select(labelled)] | length,
         body_only: [.[] | select(trailered and (labelled | not))] | length}'
  ```
  <!-- spellchecker:on -->

  `classified` counts items with a class label; `body_only` counts items
  whose class is recorded only as a body trailer, never added to it.

  Two mechanics worth not rediscovering. `gh issue list` has **no
  `--argjson`**, so pipe to `jq` instead of using `--jq`. And jq's regex engine
  does **not** honor `(?m)`, so the trailer is anchored with `(^|\n)`.

  The trailing `( |\r|\n|$)` is a **token boundary, not merely a non-digit**:
  it rejects `C12` after matching `C1`, and equally rejects `C2foo` and `C3?`,
  which a `[^0-9]` guard would have counted as canonical. Every widening of
  this pattern inflates the `body_only` figure, so keep it strict.
  The canonical trailer always continues with a space or ends the line.

  Both line-ending alternatives are required, and both are easy to drop as
  redundant. Because the engine is not multiline, `$` means end of the whole
  body, so a bare `Work-class: C2` followed by any further body section
  matches only via `\n`; and a CRLF body needs `\r` (issue and PR bodies
  with CR line endings occur in practice). Omit either and a
  body-stamp repo reports a `body_only` figure of zero and looks fully labeled
  when it is not.

  **`--limit` is a ceiling, not an all-pages switch.** It is documented as
  "maximum number of issues to fetch", and its default is 30, so an
  unbounded call silently under-reports any backlog past thirty, and a
  `--limit 500` call silently under-reports one past five hundred. Raising
  the number only moves the cliff. That is why the command reports
  `truncated` alongside the count: **if `truncated` is true both figures are
  floors, not totals**. Raise `LIMIT` and re-run until it reports false.
  (`gh api --paginate` fetches every page, but returns raw REST issues
  without the `gh`-computed fields this query reads, so the explicit
  ceiling plus a truncation flag is the honest shape here.)

  A repository that records classifications only as body trailers, or not at
  all, merges exactly as one with labels: a missing label is a missing
  record, not a hold.

Continue: [per-repository-profile-surfaces.md](per-repository-profile-surfaces.md).
