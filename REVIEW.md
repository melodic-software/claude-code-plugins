# Review instructions

Criteria this repository adds to the organization's
[`REVIEW.md`](https://github.com/melodic-software/standards/blob/main/REVIEW.md). CI appends this
file, as it stands on the base branch, to that one for each review stage. A local review also reads
the per-concern rules [`docs/review/README.md`](docs/review/README.md) indexes; of those, only
`policy.md` reaches the CI stages.

A finding under this file is Important unless its rule says otherwise. Report each rule the change
breaks once, at the line that breaks it.

## Plugin manifests

When the diff changes a `.claude-plugin/plugin.json` or `.claude-plugin/marketplace.json`, compare
the base and head manifests:

- **A `userConfig` field's `default` changed, or a field removed:** the pull request says why, since
  the change reaches every user who never set the value. No stated reason is a finding.
- **A default change that widens what a guard allows** (the code that reads it gates, caps,
  confirms, limits or costs something) is a security finding whatever the pull request says.
- **A field gains or changes `options`:** the pull request names the client version floor that
  raises. No named floor is a finding.
- **A new field** has the default a user who never opens settings should get.
- **The bump level** in the changelog fragment (`bump:` in `.changes/<plugin>/`) matches the change
  under [Semantic Versioning](https://semver.org/#summary). A level below the change's is a finding.
- **The `description`, `keywords` and marketplace entry** describe what ships after this change. A
  capability they name that the diff removes, or one the diff adds that they omit, is a finding.

Field semantics:
[plugin manifest reference, user configuration](https://code.claude.com/docs/en/plugins/manifest-reference#user-configuration).

## Bulk-call cost

A field, flag or limit added to a call that fetches many items costs the server that work for each
item. Weigh it at the limit the code at head sets, or at the service's maximum when the code sets
none, never at the count an author's run happened to fetch, against the job's time budget and the
service's timeout. A cost that can exceed either one at that limit is a confirmed defect on this
head, not a speculative one: report it, naming the limit, the work per item and the budget or
timeout it exceeds.

## Findings

- A review posts at most five Suggestion-severity findings (🟡 Nit), choosing the five with the most
  consequence. It reports how many more it found as a count in the summary, and posts none of them
  inline. Critical and Important findings, `blocking` findings, and `manifest <field>: flag` lines
  are never capped by this limit:
  [Code Review: Choose what to write in REVIEW.md](https://code.claude.com/docs/en/code-review-customize#choose-what-to-write-in-review-md).

## Code comments

Findings under this section are Suggestions; leave to the comment lint what it already judges.

- A comment a change adds to code is one the [comment rule](https://github.com/melodic-software/standards/blob/main/standards/engineering/code-comments.md)
  or the floor (`/code-tidying:remove-comments`, "Postures") keeps.
- When a change deletes a comment that held a rule, and breaking that rule could do harm, a test, a
  type or a lint check in the same change holds it.
- The comment lint (`conventions.commentPolicy` in `automation.json`, layered over
  `comment-policy.org.yaml` in `standards_repository`) judges each comment line a change adds by
  shape. It cannot tell whether a link says what forces the code: open the link.
- A comment moved in from another file counts as added; one only re-indented or moved within its
  own file does not.
- A lint finding in a workflow file or a hook manager's config is fixed by hand:
  `/code-tidying:remove-comments` skips those paths unless given its `override` argument.

## Linters

- A pull request that bumps a linter or formatter version, adds a rule, or changes its
  configuration fixes every finding it raises across the whole tree, so the default branch stays
  clean when it merges. A finding it cannot fix gets a suppression with its reason, in the same PR.
- When a new rule's findings are too many to fix in one reviewable PR, the PR follows
  `/toolchain:ratchet`'s lint rollout rule instead, making it a **baselined rule**. Its baseline is
  the record that it is one; this file keeps no list.
- A baselined rule's violations go down three ways at once: a whole-tree fix PR at any time, a
  pre-commit hook that makes whoever changes a file fix that file's violations, and a loop (the
  `toolchain` plugin's `fix-baseline` skill) that fixes them one PR at a time (never editing a file
  an open PR changes, labeling its PRs, stopping while 5 are open). The PR that baselines the first
  rule also builds the hook and that loop. Lower the baseline with each fix and clear it at zero.

## Tests

- A test feeding a parser another script's, service's, or API's output must take its fixture from
  that producer's real output (a captured sample beside the test, or running the producer in the
  test). Flag hand-built fixtures whose columns, fields, or aggregate counts nothing ties to the
  producer.
