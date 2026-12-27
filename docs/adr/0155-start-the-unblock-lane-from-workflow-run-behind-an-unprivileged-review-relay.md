# Bridge review submissions into the unblock lane through an unprivileged relay workflow

This repository starts the shared unblock lane not only after failed checks or automated reviews, but also when a reviewer submits requested changes. Because `pull_request_review` executes the workflow file from the pull request's merge ref, running the privileged unblock lane directly on that event would let a pull request rewrite the workflow holding model and push credentials. A zero-permission relay workflow therefore handles `pull_request_review` submissions, and this repository's unblock caller starts from `main` on `workflow_run` when that relay completes, extending [ci-workflows ADR 0008](https://github.com/melodic-software/ci-workflows/blob/main/docs/adr/0008-start-the-unblock-lane-from-workflow-run-with-no-cache.md).

## Considered options

- **Start the unblock lane directly on `pull_request_review`**: runs the pull request's workflow file beside privileged credentials.
- **Omit reviewer-submitted triggers like the standard org caller**: leaves human-requested changes outside the automatic unblock loop here.
- **Poll pull request reviews on a schedule**: delays fixes and spends workflow runs on pull requests with no new feedback.

## Consequences

- Because a pull request controls the relay workflow's contents, the unblock caller treats the relay strictly as an untrusted signal, validating only GitHub-recorded run metadata and fresh pull request state from `main`.
- This repository maintains its own unblock caller instead of receiving the synced standards template.
