# The pr-verify commit status: clearance

`release-publish-plugins.yml` queues a release pull request only once its head's `pr-verify`
status, posted by GitHub Actions, is success; it runs when each `pr-require-checks` run or re-run
attempt on `release/plugins` completes, and the verdict re-runs ci-status, so the queue follows
the verdict. A lift by `lift-verify-fail` wakes no release run; the next trigger or the schedule queues it. A head can show success while the merge gate still refuses it (an earlier
FAIL at a passing head, or an approval dismissed after its lift); the group commit's status follows
the gate, so neither merges. A fork head gets no status.
