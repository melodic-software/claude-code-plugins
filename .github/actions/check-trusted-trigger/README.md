# check-trusted-trigger

Gate a CI lane on what triggered it, before its model step. The lane proceeds only for a PR from
this repository whose event actor, PR author and re-runner are all on the trusted-actor list
([ADR 0049](../../../docs/adr/0049-run-ci-lanes-on-github-hosted-runners-under-trigger-and-token-hardening.md)
conditions 1 and 2,
[ADR 0051](../../../docs/adr/0051-start-pr-fix-ci-from-workflow-run-for-same-repository-trusted-prs.md)
condition 1 and the actor and author parts of condition 2).

## Inputs

[`action.yml`](action.yml) declares five top-level `with:` inputs with their defaults and
descriptions:

| Input | Purpose |
| --- | --- |
| `github-token` | Read-only token for fetching the PR and this run's record (default `${{ github.token }}`). Must be passed as a dedicated input, never in `options-json` or `payload-file`. |
| `standards-path` | Path to a `melodic-software/standards` checkout containing `components/trusted-actors/trusted-actors.json`. |
| `lanes-app-id` | Numeric user id of the lanes App bot when it vouches for an upstream review or App-triggered issue event. |
| `options-json` | Optional JSON object carrying kebab-case policy and gate options (default `{}`). Overrides values from `payload-file`. |
| `payload-file` | Optional path to a JSON file carrying kebab-case policy and gate options. |

Pass all policy and gate options as kebab-case keys inside `options-json` (or `payload-file`),
including `pr-number`, `require-pr`, `require-kind`, `denied-actor-ids`, `fault-reason`,
`app-label`, `app-field-id`, `app-field-option`, `app-field-name`, `app-field-option-name`,
`app-field-config`, `bot-sender-ids`, `issue-author`, `trusted-workflow-run-path`,
`trusted-workflow-run-job`, `event-name` and `event-path` (as well as `standards-path` and
`lanes-app-id` when not passed as top-level inputs). Unknown keys, invalid JSON, unreadable
`payload-file` paths, and `github-token` inside `options-json` or `payload-file` fail closed with
`list-unreadable`. When invoked through `action.yml`, ambient legacy environment variables are
ignored.

```yaml
- name: Check trusted trigger
  id: gate
  uses: ./.github/actions/check-trusted-trigger
  with:
    standards-path: ${{ steps.standards.outputs.path }}
    lanes-app-id: ${{ vars.AUTOMATION_LANES_APP_SENDER_ID }}
    options-json: >-
      ${{ format('{{"pr-number":{0},"require-pr":true,"denied-actor-ids":{1},"fault-reason":true}}',
          toJSON(inputs.pr), toJSON(vars.AUTOMATION_LANES_APP_SENDER_ID)) }}
```

## Rules

- **List.** The file must hold `version: 1` and an `actors` array whose entries have exactly an
  integer `id` of at least 1, a string `login` and a `kind` of `human` or `bot`. Matching is on
  `id`, because a login can be renamed and later registered by someone else.
- **`pull_request`.** Same repository when `pull_request.head.repo.full_name` equals the
  repository; a null head repo is a fork. Actor is `sender`.
- **`workflow_dispatch`.** Fetches the PR named by `pr-number`; a null head repo is a fork.
  Actor is `sender`. `GET /pulls` can lag a push by minutes, so a same-repository PR is re-read
  after 5, 10, 20 and 25 s until its `head.sha` equals its branch ref; if they never agree, or
  the branch ref is missing, the lane stops with `head-lag` rather than gate a stale head, since
  the push that moved the branch is gated by its own run. A failed read stops with `no-pr`. A
  fork's ref is not read. A dispatch made with `GITHUB_TOKEN` names `github-actions[bot]`
  (id 41898282) as sender; that bot is not listed, so the sender check stops it with
  `untrusted-actor`.
- **Actor-only mode (`require-pr: false`).** No PR is read and the PR outputs stay empty. Only
  `push`, `workflow_dispatch` and `issues` are handled; any other event stops with `no-pr`. A
  `workflow_dispatch` or `issues` event checks `sender`, on `issues` the account that applied the
  label (denied stops with `bot-actor`, unlisted with `untrusted-actor`); every event checks the
  re-runner below. With `require-kind: human`, the
  sender and the re-runner must be listed as `kind: human`. Any `require-pr` value other than `true` or `false`, or `require-kind` value other
  than empty or `human`, stops with `no-pr`.
- **App label or field (`app-label`, `app-field-id` and `app-field-option`).** On an `issues`
  event with `require-kind: human` whose sender is `lanes-app-id`, the event must be `labeled`
  with exactly `app-label`, or `field_added` setting field `app-field-id` to option
  `app-field-option`, or it stops with `bot-actor`; that event alone admits the issue, and no
  comment or edit history is read. An event with no issue number stops with `untrusted-actor`.
  The re-runner, read as below, must be the App (its id listed) or a listed human, not denied,
  or it stops with `untrusted-rerunner`. With `app-label` empty and the field pair unset (either
  id empty or not a positive integer), the App is denied on every event.
- **`workflow_run`.** Same repository when `workflow_run.head_repository.full_name` equals the
  repository. The PR is looked up from the run's head SHA, because `pull_requests` is empty for
  more than forks: exactly one open same-repository PR whose head is still that SHA, or `no-pr`.
  Actors are `sender`, `workflow_run.actor` and `workflow_run.triggering_actor`: all three must
  be listed, because ADR 0051 requires the actor that started the failed run to be trusted.
- **Author.** The PR's `user.id` must be listed.
- **Re-runner.** A re-run keeps the original event and its actors, so the account that started
  this attempt is checked as well, by id: this run's own record, read through
  `GET /actions/runs/{github.run_id}`, must have that `id`, a `run_attempt` equal to
  `GITHUB_RUN_ATTEMPT`, and a `triggering_actor.id` that is listed and not denied. A malformed run
  id or attempt, a failed or malformed read, or an unlisted or denied re-runner stops with
  `untrusted-rerunner`.
- **Denied ids.** When `sender` or a `workflow_run` actor has an id in `denied-actor-ids`, the
  lane stops with `bot-actor`, even though that actor is listed; a re-run by a denied id stops
  with `untrusted-rerunner`. A value that is not a list of positive integers stops with
  `list-unreadable`.
- **Head ref.** The PR's head branch must match `^[A-Za-z0-9._/-]+$`; any other branch name, such
  as one carrying `$(`, stops with `no-pr`.
- **Base.** The PR's `base.ref` must equal the payload's `repository.default_branch`, or the PR
  must be a layer of a native stack whose `stack.base.ref` equals it, on `pull_request`,
  `workflow_dispatch` and `workflow_run` alike. Lanes read the list and scripts from the default
  branch, so a stack layer's `base-sha` output is `stack.base.sha`, a default-branch commit, never
  its own `base.sha`, the unmerged layer below. A PR into any other branch outside such a stack, a
  stack into another branch, a malformed `stack.base.sha`, and a payload without the default
  branch stop with `untrusted-base`. The `workflow_run` GraphQL fallback carries no stack, so a
  layer read through it stops too.
- **`no-pr` for everything unhandled.** Any other event (including `pull_request_target`), a
  missing or malformed `pr-number`, an empty repository, an unreadable event payload, a PR fetch
  that fails, and a `workflow_run` with zero or more than one matching open PR all stop with
  `no-pr`; the reason set has no separate error value.

Pass the job token (the default, `${{ github.token }}`) as `github-token`. The gate runs before
any App token exists, so the job token is the only one available, and it needs
`pull-requests: read` to fetch the PR on `workflow_dispatch` and `workflow_run`. That grant is
read-only, so no write token reaches the model. A token that cannot read the PR stops the lane
with `no-pr`. Every path reads this run's own record for the re-runner; on this public repository
the job token reads it without `actions: read`, and a token that cannot stops the lane with
`untrusted-rerunner`.

## Outputs

[`action.yml`](action.yml) declares each output and its description.

Reasons are checked in the order list and denied ids, event and PR, head lag, fork, base, denied actor, actor,
re-runner, author. Every failure, including
an unreadable payload or a failed API call, ends in `proceed=false`, and the step always exits 0.
Set `CLAUDE_BRANCH` for the model step from `head-ref`, and record `head-sha` before the model runs
for `check-signed-commits` (retired).

Pass every output, `head-ref` included, to later steps through `env:` and read it as a shell
variable. Never write `${{ steps.gate.outputs.head-ref }}` or any other output inside `run:`: the
runner pastes it into the script before the shell parses it.

## Job contract

A lane job that uses this gate:

- Sets `permissions: contents: read, pull-requests: read`, both read-only. claude-code-action
  passes the job's `GITHUB_TOKEN` into the model's environment, so
  every write goes through the lane's App token.
- Checks out the base SHA to `.base/` before the gates, and the PR head only after both pass, so
  a PR cannot change the list or scripts it is judged by.
- Runs this gate and [`check-kill-switch`](../check-kill-switch/README.md) with no
  `continue-on-error`.
- Gives the model step, and the App token step before it, this condition:

  ```yaml
  if: steps.kill.outputs.proceed == 'true' && steps.gate.outputs.proceed == 'true'
  ```

  A gate step that errors or writes no output leaves `proceed` empty, which also stops the lane.
- Mints the App token only after both gates, so a stopped lane never holds one.

## Tests

`npm test` in this directory runs `node --test` over recorded-shape event and API fixtures, with
no network; `scripts/run-outside-node-suites.sh` runs it in CI.
