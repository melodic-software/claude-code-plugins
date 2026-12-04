# Fixture page for https://docs.github.com/en/actions/how-tos/write-workflows/choose-when-workflows-run/control-workflow-concurrency

- `concurrency` group per workflow and PR with `cancel-in-progress: true` on PR workflows only, never deploy or release runs; GitHub states it cancels the running run in the group
