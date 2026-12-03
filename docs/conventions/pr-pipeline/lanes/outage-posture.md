# Outage posture

Every lane pauses and resumes through an outage by these six elements (#9205, owner decision
Q677). [The outage posture audit](../../../outage-posture-audit.md) records each lane's verdicts.

1. **Retries.** Scripts retry and the model never does. Each call gets at most 3 attempts. A
   script waits for `retry-after` when the header is present. For a primary rate limit it waits
   until `x-ratelimit-reset`, and for a secondary limit at least 60 s. Otherwise it uses capped
   exponential backoff with full jitter. A wait longer than a small per-step budget counts as
   unknown under element 2 instead of a sleep. The exception is work-resolve-issue's steps after
   the model ran: their budget, `WAIT_BUDGET_SECONDS.workResolveIssue` in
   `.github/actions/log-api-budget/rate-guard.mjs`, waits out a reset that comes
   within it, inside raised timeouts, since failing there drops finished work (#16642). So do
   a merge group's two waits, sharing `WAIT_BUDGET_SECONDS.mergeGroup` so that together they
   stay inside the merge queue's check timeout: check-plugins' read of the queued pull request
   first, since four gates refuse without it and eject the group, then ci-status's verdict
   reader after a read it did not send below the read floor, for what the first left, before
   it judges again (owner decision D417). Non-idempotent writes are never retried.
2. **Unknown holds.** A failed read, or a 200 whose completeness check fails, makes the verdict
   unknown. The lane then holds, files nothing, merges nothing, and exits green with a notice.
3. **Next tick probes.** The next existing cron tick is the probe. There is no stored breaker, no
   re-arm and no status-page trigger (element 5).
4. **Positive evidence.** A lane demotes or files a failure only on positive evidence from a
   complete read. When a later complete read contradicts a record the lane filed, the lane closes
   it.
5. **Status page.** The GitHub status page may stop work but never starts it. A lane may idle while
   the page lists an Actions outage, and it resumes only when the page is green and its own reads
   succeed. The page never opens or closes a record, and a hold notice may quote it as context
   (owner decision, #12292).
6. **No extra load.** Reads are serial and repeated polls send conditional requests (`etag`).
   Scheduled lanes keep the default single-pending concurrency. Optional work is skipped while the
   state is unknown, and other lanes stay off minute 0.
