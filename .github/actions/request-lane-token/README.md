# request-lane-token

Get the lane App token for one write activity from the lanes token broker, in place of minting it
from the App private key. The job sends its GitHub OIDC token to the broker, which checks it and
returns one installation token for this repository, scoped to the effect the default-branch config
gives the activity and valid for at most one hour. No workflow holds the App key.
[ADR 0058](../../../docs/adr/0058-mint-lane-app-tokens-through-an-oidc-broker.md) records the
decision; [The broker](#the-broker) says what the broker checks.

`mode: check` asks the broker's check endpoint whether a read lane may run, and mints nothing
([Check mode](#check-mode)).

## Inputs

[`action.yml`](action.yml) declares each input with its default and description.

## Outputs

[`action.yml`](action.yml) declares each output and its description.

## What it does

1. Fails red when either variable is empty, when the resolved grant is not `read` or `write` for
   each of `contents`, `pull-requests` and `issues`, or when the job lacks `id-token: write`.
2. Requests an OIDC token for `audience` and masks it. A transient failure of that request (HTTP
   5xx or 429, or a curl timeout or connection error) is retried inside step 3's budget, with the
   `github-unavailable` backoff below; a last transient failure fails red with an error naming the
   HTTP status or curl exit, titled `GitHub rate limit` on a 429 and `GitHub server error`
   otherwise. Any other failure is final.
3. Sends a `POST` to `broker-url` with `Authorization: Bearer <OIDC token>` and the body
   `{"lane", "activity", "pr_number"?, "issue_number"?, "release"?, "dispatcher_run_id"?}`. It sends
   at most three requests, each with a fresh OIDC token, counting step 2's retries, and retries only
   two 503s that come before the broker reserves the job's mint, as GitHub's
   [rate-limit guidance](https://docs.github.com/en/rest/using-the-rest-api/rate-limits-for-the-rest-api#exceeding-the-rate-limit)
   asks:
   - `github-rate-limited`: GitHub rate-limited the broker. The retry waits exactly the
     `Retry-After` header (a minute when it is absent) plus up to 20 seconds of jitter, cut to fit
     the budget below. When that wait does not fit, it fails red at once (holds green under
     `rate-limit-hold-ok`), naming the limit kind
     (`primary` or `secondary`), its resource and the time it resets.
   - `github-unavailable`: another broker call to GitHub failed. The retry waits a random 0 to 20
     seconds, then 0 to 40 (full jitter), or a longer `Retry-After`.

   The waits add up to at most 60 seconds, the per-step budget of the outage posture's retry rule
   ([element 1](../../../docs/conventions/pr-pipeline/README.md#outage-posture)); a wait past it is not taken. `mint-unavailable`, a failed mint
   after the broker reserved the job's one mint, is final, and its failure says so; a retry would
   be denied `already-minted`, and a failure after a retry names the 503 before it. Every other
   answer is final, and no response at all fails red with `broker-unreachable`, since a 200 lost in
   transit leaves a token nobody revokes.
4. Any status but 200 fails red with `lane-token-denied`, the HTTP status, and the broker's
   `reason` and `detail`, printed as one line of data ([The broker](#the-broker) points at the list).
   With `superseded-ok: true`, a 403 with reason `workflow-modified` warns and ends green instead,
   setting no output, so steps gated on the `token` output skip. With `pr-workflow-change-ok: true`,
   such a 403 for a workflow file the PR changes ends green with `skip-reason` set
   ([below](#a-workflow-file-the-pr-changes)). With `kill-switch-ok: true`, a 403 with reason
   `kill-switch` ends green with a notice and `skip-reason` `kill-switch`, setting no token. With
   `rate-limit-hold-ok: true`, a last answer of 503 `github-rate-limited` holds green the same way,
   with a `Lane token hold` notice and `skip-reason` `rate-limited` (the outage posture's element 2).
   With `pr-not-open-ok: true`, a 403 `pr-not-eligible` whose detail is exactly `pull request
   <pr-number> is not open` ends green with a `lane-token-pr-closed` notice and `skip-reason`
   `pr-not-open`: the PR merged or closed while the run waited.
5. On 200, masks the token, then compares the broker's `effect`, `permissions`, `lane`, `activity`
   and `repository_ids` with this job's values (`pull-requests` is `pull_requests` in the API). Any
   difference revokes the token and fails red with `effect-mismatch`. That happens when the PR's
   base SHA and the default-branch tip resolve the activity differently.
6. Writes the outputs. Any failure after the broker issued a token attempts to revoke it, and prints the status, before the step
   exits.
7. When the 200 carries an optional `rate_limit` object (`remaining`, `limit` and `reset` in epoch
   seconds), the lanes App's REST quota at the mint, it writes an `api-budget` notice,
   `mint lanes-app core remaining=R used=U limit=L reset=<ISO>`, and a job summary line. The
   monitoring lane reads that notice from lane runs, since its `GITHUB_TOKEN` cannot read the App's
   quota. With no `rate_limit` it writes nothing more; with one that is not three whole numbers,
   `remaining` at most `limit`, it warns `lane-token-quota-unread` and still passes.

It does not revoke a token it handed out; the workflow does ([Revoking the token](#revoking-the-token)),
because a composite action has no post step.

## Use

Run it from the base checkout before any head checkout, after resolving the lane grant:

```yaml
- name: Request the lane token
  id: lane-token
  if: steps.config.outputs.applies == 'true'
  uses: ./.base/.github/actions/request-lane-token
  with:
    broker-url: ${{ vars.LANES_BROKER_URL }}
    audience: ${{ vars.LANES_BROKER_AUDIENCE }}
    lane: ${{ inputs.lane }}
    activity: ${{ inputs.activity }}
    pr-number: ${{ steps.gate.outputs.pr-number }}
    effect: ${{ steps.config.outputs.effect }}
    contents: ${{ steps.config.outputs.contents }}
    pull-requests: ${{ steps.config.outputs.pull-requests }}
    issues: ${{ steps.config.outputs.issues }}
```

The job needs `permissions: id-token: write`, and so does the caller job that grants it.

## A workflow file the PR changes

The broker refuses every mint as `workflow-modified` while a PR changes the caller workflow, and the refusal does not say whether the PR or the default branch
changed the file. With `pr-workflow-change-ok: true` the step skips only when:

1. the answer is 403 with reason `workflow-modified`;
2. its `detail` is exactly `<file> differs from refs/heads/<default-branch>`, where `<file>` is a
   `.github/workflows/*.yml` or `*.yaml` path; and
3. `GET /repos/{owner}/{repo}/compare/<default-branch>...<head-sha>`, read with `github-token`,
   lists `<file>` as a `filename` or a renamed file's `previous_filename`. The three-dot compare
   lists what the head changed since its merge base with the default branch; GitHub lists at most
   300 changed files, so a file past that is not found and the step stays red.

It then writes `lane-token-skipped: ...` with the reason and file to the job summary as a notice,
sets `skip-reason=workflow-modified`, sets no token and exits 0. Every
other case fails red as step 4 says, with `; not skipped: <why>` appended for a `workflow-modified`
refusal: a detail that does not parse, a file the compare does not list, or a compare that cannot
be read. The compare is GitHub's, at the gated head, and the caller passes the input only on a
`pull_request` run, which executes the PR's own workflow files: a dispatched run executes the
default branch's files, so its refusal means the default branch moved and must stay red. Text the
PR's code writes never reaches the decision. A PR that changes the workflow running the job already
controls that job, so this adds nothing it could not already do.

## Check mode

With `mode: check` the action takes only `broker-url`, `audience`, `lane` and `activity`, and
`issue-number` from an `intake-triage.yml` dispatch, which must pass it; a `pr-number`, `release`,
effect or grant fails it red, and so does an `issue-number` from any other caller or a missing one
from intake, so a check never carries the write path's inputs. It posts to `broker-url`, retrying a 503 `github-unavailable` or `github-rate-limited` as in step 3, with its final `/token` replaced by `/check` (a URL
that does not match `^https://[^/]+/(.+/)?token$` fails red), with the body `{"lane", "activity"}` (plus `issue_number`, a JSON integer, from intake), and passes only on a 200
whose `decision` is `allow` and whose `lane` and `activity` are its own. Any other answer fails red
with `lane-check-denied`; no response is `broker-unreachable`. An allow sets `allowed=true`. With
`kill-switch-ok: true`, a 403 `kill-switch` ends green with a `lane-check-stopped` notice,
`skip-reason=kill-switch` and no `allowed`, so the job reads the allow from `allowed`, never from
the step's outcome.

```yaml
- name: Ask the broker whether the lane may run
  if: steps.kill.outputs.proceed == 'true'
  uses: ./.base/.github/actions/request-lane-token
  with:
    mode: check
    broker-url: ${{ vars.LANES_BROKER_URL }}
    audience: ${{ vars.LANES_BROKER_AUDIENCE }}
    lane: ${{ inputs.lane }}
    activity: ${{ inputs.activity }}
    kill-switch-ok: true
```

## Revoking the token

The job revokes the token as soon as the work that needs it is done, in a final step with
`if: always() && steps.<id>.outputs.token != ''` and `continue-on-error: true`, running
[`revoke-lane-token.sh`](../../scripts/lib/revoke-lane-token.sh) with the token as `GH_TOKEN`. It
sends `DELETE /installation/token` and never fails the job: a 204 is logged, and any other answer is
a `::warning::` that the token expires within the hour. It is a backstop for an honest activity that
did not clean up, not a control against a hostile one: whatever holds the token can write the
runner's files.

## The broker

An Azure Function holds the lanes App key as a sign-only Key Vault key and exchanges the job's OIDC
token for the installation token. Its code, policy and Azure resources live in
`melodic-software/azure-iac`'s
[`lanes-token-broker`](https://github.com/melodic-software/azure-iac/tree/main/src/lanes-token-broker):
[`broker-policy.json`](https://github.com/melodic-software/azure-iac/blob/main/src/lanes-token-broker/src/broker-policy.json)
lists the callers and the events each may mint on, and
[`deny.mjs`](https://github.com/melodic-software/azure-iac/blob/main/src/lanes-token-broker/src/deny.mjs)
lists every refusal reason.

| Variable | Value |
|---|---|
| `LANES_BROKER_URL` | The token endpoint, `https://<host>/api/token` |
| `LANES_BROKER_AUDIENCE` | The audience the job requests its OIDC token for, `melodic-lanes-token-broker` |

Both are organization variables declared in github-iac
([ADR 0015](https://github.com/melodic-software/github-iac/blob/main/docs/adr/0015-oidc-token-broker-for-pr-pipeline-lane-app-tokens.md)).

This repository's own workflows mint in their own jobs, through
[`setup-maintenance-write`](../setup-maintenance-write/action.yml) or this action directly, with no
`pr_number`, `issue_number` or `dispatcher_run_id`:

- `upstream-apply-changelog.yml`, on its `schedule` or a `workflow_dispatch`, sends `release`, the
  Claude Code release it works as `MAJOR.MINOR.PATCH`; the broker refuses `release` from any other
  caller.
- `maintenance-tidy-code-upkeep.yml`, on its `schedule` or a `workflow_dispatch`, gets a branch push
  or a pull request open only.
- `maintenance-measure-skill-edit.yml`, on a `workflow_dispatch` only, has the same limits; the broker
  sees neither its branch nor the draft flag, so
  [`hill-climb-publish.mjs`](../../scripts/plugin-eval/hill-climb-publish.mjs) holds it to
  `chore/hill-climb-*` and a draft pull request.
- `maintenance-scan-architecture.yml`, on its `schedule` or a `workflow_dispatch`, for its
  `file-architecture-findings` activity only, with issues write and nothing else.

A dispatch, and a re-run of any of them, must be started by a listed human; a scheduled run has no
actor check. Each job mints one effect: the broker never grants `contents` and `pull_requests` write in one mint, nor `merge` or
`actions`. It derives the grant from the default-branch tip's config, never from the request, and
mints a token for this repository only, with exactly `contents`, `pull_requests` and `issues`; step
5 catches a job whose base SHA resolves the activity differently. It reserves the job's
`check_run_id` before it mints, so a second request from the job is denied `already-minted`. It
reads the kill switches live, so a `kill-switch` refusal means a switch turned on after the job's
own kill-switch step read it.

[`scripts/check-app-key-references.sh`](../../../scripts/check-app-key-references.sh) fails
`lint-repo` when any file under `.github/workflows/` or `.github/actions/` names
`AUTOMATION_LANES_APP_PRIVATE_KEY`, `app-private-key` or `AUTOMATION_LANES_APP_CLIENT_ID`, so no
workflow holds the lanes key or mints as the lanes App outside the broker.

Residual: any step of the minting job can request an OIDC token for another audience, so whatever
the job runs can reach any relying party that trusts this organization's tokens. The broker refuses
a second mint for the job.
