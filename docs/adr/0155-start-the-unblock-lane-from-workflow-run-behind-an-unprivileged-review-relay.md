# Start the unblock lane from workflow_run, behind an unprivileged review relay

The unblock lane fixes a pull request after its checks fail, its automated review ends, or a
reviewer requests changes. It receives model credentials and can get a token that pushes to the
branch, so the pull request must not supply the lane's workflow file. It starts on `workflow_run`,
which runs the default branch's copy, or by hand from `main`. A submitted review first runs a
separate workflow with no permissions, and the lane starts when that one completes.

## Considered options

- **Start directly on the review event.** GitHub runs that event from the pull request's merge ref,
  so a pull request could rewrite the workflow that holds the credentials.
- **`check_run` or `check_suite`.** Neither
  [starts a workflow](https://docs.github.com/en/actions/reference/workflows-and-actions/events-that-trigger-workflows)
  for checks that GitHub Actions created, which includes our CI.
- **`pull_request_target`.** It fires on pull request activity, not when CI finishes.
- **Poll on a schedule.** It delays each fix and spends runs on green pull requests.
- **A dispatcher on `main` that uses `workflow_dispatch`.** An earlier design, since removed. A run
  dispatched with `GITHUB_TOKEN` names only `github-actions[bot]`, not the run that sent it.
  Trusting that bot would let any workflow with `actions: write` start the lane, so the trigger gate
  and the token broker each needed a special check of the dispatcher.

## Consequences

- The pull request controls the relay's file, so the lane trusts only what GitHub records about the
  relay's run, such as its path, head commit and actor. It then reads the pull request again and
  stops if the head has moved.
- The lane uses no Actions cache. It runs commands on the pull request's code in the default
  branch's cache scope, so a cache it wrote could carry that code into other runs on `main`.
- GitHub starts no `pull_request` run on a pull request with a merge conflict, so the lane may never
  start there on its own. A trusted person can start it by hand.
- Repositories that call the lane through the
  [standards caller](https://github.com/melodic-software/standards/blob/main/components/pr-unblock/README.md)
  start it the same way, without the relay.
