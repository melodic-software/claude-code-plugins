# Post the `code-review` plugin's comment

`/code-review:code-review` is parallel reviewers plus validation subagents over an open PR. Run it
only when the user asked to post the review comment, and then pass `--comment`: its default run has
no parse contract here, so without the opt-in it is skipped and named in `## Surfaces`. A PR is its
only target. Absent → note the skip.

For what each form does, fetch
[code-review plugin: Commands](https://github.com/anthropics/claude-plugins-official/tree/main/plugins/code-review#commands)
and [`commands/code-review.md`](https://github.com/anthropics/claude-plugins-official/blob/main/plugins/code-review/commands/code-review.md)
live. Recheck trigger: the command gains a documented output schema a parse contract could rest on.

Before dispatching, run `gh pr view <n> --json comments --jq '[.comments[].id]'` and record the
printed array as a literal: the fetch afterwards finds the comment by which IDs are new, and a shell
variable would be gone by then. Then dispatch with `--comment`. Its findings are in the PR comment,
not in what the dispatch returns, so fetch the comment back with that array as
[`findings-normalization.md`](../../../reference/findings-normalization.md) "Per-surface parse
contracts (Stage-0 inputs)" says, and normalize it there.
