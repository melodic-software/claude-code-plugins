# The local babysit lane: recheck and audit

  A workflow patch that gains a `secrets` reference (`secrets.NAME`, `secrets.*`,
  `secrets['NAME']`, `toJSON(secrets)`, `secrets: inherit`, or the bare `secrets` context anywhere
  in a `${{ }}` expression outside a string, such as `${{ secrets }}` or
  `contains(secrets, 'X')`, or in an `if:` value without `${{ }}`, job or step level, quoted or a
  block scalar; every `${{` starts a fresh read, and an expression whose string is
  still open where its read ends counts as one) scores HIGH as
  `secret-exposure-review`, and a workflow or composite action patch that gains a `uses:` of
  `run-claude-cli` or any `claude-code*` action or image (matched ignoring case) or a run line
  invoking `@anthropic-ai/claude-code` scores HIGH as `agent-surface-review`, each counted against
  the lines it removes, an expression split across a folded scalar read whole, so a moved line or
  a repin is not new; so does a composite action file with no patch to read, unless it is deleted,
  re-moded, or renamed from another composite action, with no line added. The secrets
  reference is also read from the head text against the base text, so a workflow with no patch is
  not skipped. A workflow whose token gains a write scope scores HIGH as
  `permission-widening-review`: base and head are parsed (PyYAML; without it, the text alone) and
  each job's write scopes compared, a job left with no `permissions:` of its own or at the top level
  counting as a gain because it runs on the repository default, an added file compared against
  none, and unread text, a repeated key or an alias holding. One that gains a `pull_request_target`,
  `workflow_run`, `issues`, `issue_comment`, `pull_request_review`, `pull_request_review_comment`,
  `discussion`, `discussion_comment` or `repository_dispatch` trigger scores HIGH as
  `privileged-trigger-review`. These widen what a
  credential, an agent or a write token can reach, not only spend, so a person clears them and no
  cost decision does.

  Accepted: a `secrets` reference moved within one file is net zero, so `secret-exposure-review`
  does not see it, and it adds no charge, so the cost hold does not either; where it moved is the
  review lanes' call. Other new triggers, a removed `concurrency` or job `if:` guard, matrix growth
  and `max-parallel`, a non-Claude model action, and paths outside the ones above (a workflow in
  a subdirectory of `.github/workflows/`, an ARM template under another name) are left to the
  review lanes' cost hold, which holds for a real charge (`pr-review-hosted.yml`).

  The hold clears only when the pull request body links an owner decision that covers it: a
  comment on the pull request's linked issue (its closing issue, or its `Refs:` issue as
  [The pr-merge lane](pr-merge-eligibility.md) reads it) or on the pull request itself, in this repository,
  whose first line starts `**Decision recorded.** Cost:`, written by a User with admin permission
  who is not the agent identity or one of the gate's own logins, not posted through an App, and
  never edited; one on the closing issue must also be created after the pull request was. The
  comment must also carry, outside HTML comments, the owner's words after `verbatim:` in
  double quotes (`Owner, verbatim: "<his words>"`). A cleared hold is auditable, not provable, since
  sessions post as the owner. A comment that meets every other condition but lacks the quote
  keeps the hold, and the gate's message names what it lacks. A link
  inside an HTML comment in the body counts for nothing. A push after the decision is an accepted
  residual: the decision is not bound to a head. The gate reads the linked comments only for a
  pull request the hold catches, and a failed read leaves the hold. A decision
  clears only this reason: a change that is also on the HIGH path floor still waits for a person
  to merge it. Cite the decision before the
  human-gated label lands; a body edit does not remove that label (only a new head or a person
  does). Not detected: budgets, billing settings and new paid services outside these files, and
  the shapes [#9241](https://github.com/melodic-software/claude-code-plugins/issues/9241) lists.
  azure-iac's Pulumi program is C#, and its deploy gate
  ([azure-iac#75](https://github.com/melodic-software/azure-iac/issues/75)) stops any Azure change
  for the owner at deploy time. The review lanes and the verifier judge the rest. Dependabot pull
  requests are not scored, so the hold does not apply to them.

- **Merge queue.** The wrapper enqueues with `--match-head-commit`, never `--auto`, and only when
  every required check is green. An armed auto-merge request on the pull request is a refusal, and
  the wrapper disarms it.
