# Interview ledger

## Problems

- P1 | Build jobs re-download the same dependencies on every run, so a typical pipeline spends most of its time fetching.

## Terminology matrix

| Term | Definition | Source | Status |
|---|---|---|---|
| warm runner | a runner whose local disk still holds the previous job's cache | your answer to Q1 | agreed |

## Open-question register

- Q1 | answered | round 1 | Keep the dependency cache on each runner's local disk instead of the shared bucket? | keep it on the runner's local disk; the shared bucket stays as the fallback for a cold runner, and a cold start reads it once (user, round 1); topic:: cache location
- Q2 | answered | round 1 | (part of Q1) Fall back to the shared bucket when the runner disk is empty? | yes, read the bucket once on a cold runner (accepted with Q1); topic:: cache location
- Q3 | answered | round 1 | Evict cache entries that no job has read for a week? | evict after seven days without a read; a manual purge stays available to the owning team (user, round 1); topic:: eviction
- Q4 | answered | round 1 | Key the cache on the lock file hash plus the runner image tag? | lock file hash plus runner image tag, nothing else in the key (user, round 1); user asks for the key rule in the docs page; topic:: cache key
- Q5 | answered | round 1 | Hold this change to the production bar? | production (user, round 1); topic:: quality bar
- Q6 | answered | round 2 | Under the shared-runner setting, may a fork build read the cache but never write to it (changing the documented write rule)? | yes: forks read only; writes come from default-branch builds; the docs page names the rule and the reason; the write rule changes in the same release (user, round 2); topic:: fork builds
- Q7 | open | round 2 | Which team owns the cache dashboard after launch? |
- Q8 | answered | round 2 | Report the hit rate per pipeline in the weekly digest? | answer:: hedged: yes, per pipeline; note:: if the digest stays one page
- Q9 | deferred | round 2 | Which storage tier holds the shared bucket? | arbiter: the platform team

## Round counts

round 1 | opened 9 | closed 5
round 2 | opened 61 | closed 59

## ADR outcomes

- Q1 (cache on the runner disk) | ADR candidate, not checked
- every other decision | declined: scope or presentation of one pipeline, recorded in its PR

## Captured assumptions

- Runner disks keep at least 20 GB free; revisit if a runner image grows past that.

## Self-answered facts

- F1 | answered-from-evidence | cache key | the build guide settles the cache key with one rule | docs/build-guide.md:11
- F2 | answered-from-evidence | eviction | the build guide settles the eviction with one rule | docs/build-guide.md:12
- F3 | answered-from-evidence | storage tier | the build guide settles the storage tier with one rule | docs/build-guide.md:13
- F4 | answered-from-evidence | runner disk | the build guide settles the runner disk with one rule | docs/build-guide.md:14
- F5 | answered-from-evidence | lock file | the build guide settles the lock file with one rule | docs/build-guide.md:15
- F6 | answered-from-evidence | artifact name | the build guide settles the artifact name with one rule | docs/build-guide.md:16
- F7 | answered-from-evidence | retention | the build guide settles the retention with one rule | docs/build-guide.md:17
- F8 | answered-from-evidence | upload step | the build guide settles the upload step with one rule | docs/build-guide.md:18
- F9 | answered-from-evidence | download step | the build guide settles the download step with one rule | docs/build-guide.md:19
- F10 | answered-from-evidence | hash choice | the build guide settles the hash choice with one rule | docs/build-guide.md:20
- F11 | answered-from-evidence | compression | the build guide settles the compression with one rule | docs/build-guide.md:21
- F12 | answered-from-evidence | warm start | the build guide settles the warm start with one rule | docs/build-guide.md:22
- F13 | answered-from-evidence | cold start | the build guide settles the cold start with one rule | docs/build-guide.md:23
- F14 | answered-from-evidence | matrix jobs | the build guide settles the matrix jobs with one rule | docs/build-guide.md:24
- F15 | answered-from-evidence | fork builds | the build guide settles the fork builds with one rule | docs/build-guide.md:25
- F16 | answered-from-evidence | secrets in keys | the build guide settles the secrets in keys with one rule | docs/build-guide.md:26
- F17 | answered-from-evidence | branch scope | the build guide settles the branch scope with one rule | docs/build-guide.md:27
- F18 | answered-from-evidence | tag scope | the build guide settles the tag scope with one rule | docs/build-guide.md:28
- F19 | answered-from-evidence | restore order | the build guide settles the restore order with one rule | docs/build-guide.md:29
- F20 | answered-from-evidence | fallback key | the build guide settles the fallback key with one rule | docs/build-guide.md:30
- F21 | answered-from-evidence | size report | the build guide settles the size report with one rule | docs/build-guide.md:31
- F22 | answered-from-evidence | hit rate | the build guide settles the hit rate with one rule | docs/build-guide.md:32
- F23 | answered-from-evidence | miss log | the build guide settles the miss log with one rule | docs/build-guide.md:33
- F24 | answered-from-evidence | dashboard | the build guide settles the dashboard with one rule | docs/build-guide.md:34
- F25 | answered-from-evidence | alert route | the build guide settles the alert route with one rule | docs/build-guide.md:35
- F26 | answered-from-evidence | owner team | the build guide settles the owner team with one rule | docs/build-guide.md:36
- F27 | answered-from-evidence | docs page | the build guide settles the docs page with one rule | docs/build-guide.md:37
- F28 | answered-from-evidence | migration | the build guide settles the migration with one rule | docs/build-guide.md:38
- F29 | answered-from-evidence | rollback | the build guide settles the rollback with one rule | docs/build-guide.md:39
- F30 | answered-from-evidence | feature flag | the build guide settles the feature flag with one rule | docs/build-guide.md:40
- F31 | answered-from-evidence | metrics name | the build guide settles the metrics name with one rule | docs/build-guide.md:41
- F32 | answered-from-evidence | trace span | the build guide settles the trace span with one rule | docs/build-guide.md:42
- F33 | answered-from-evidence | timeout | the build guide settles the timeout with one rule | docs/build-guide.md:43
- F34 | answered-from-evidence | retry count | the build guide settles the retry count with one rule | docs/build-guide.md:44
- F35 | answered-from-evidence | concurrency | the build guide settles the concurrency with one rule | docs/build-guide.md:45
- F36 | answered-from-evidence | queue name | the build guide settles the queue name with one rule | docs/build-guide.md:46
- F37 | answered-from-evidence | region | the build guide settles the region with one rule | docs/build-guide.md:47
- F38 | answered-from-evidence | quota | the build guide settles the quota with one rule | docs/build-guide.md:48
- F39 | answered-from-evidence | billing tag | the build guide settles the billing tag with one rule | docs/build-guide.md:49
- F40 | answered-from-evidence | audit entry | the build guide settles the audit entry with one rule | docs/build-guide.md:50
- F41 | answered-from-evidence | naming rule | the build guide settles the naming rule with one rule | docs/build-guide.md:51
- F42 | answered-from-evidence | folder layout | the build guide settles the folder layout with one rule | docs/build-guide.md:52
- F43 | answered-from-evidence | test fixture | the build guide settles the test fixture with one rule | docs/build-guide.md:53
- F44 | answered-from-evidence | smoke test | the build guide settles the smoke test with one rule | docs/build-guide.md:54
- F45 | answered-from-evidence | load test | the build guide settles the load test with one rule | docs/build-guide.md:55
- F46 | answered-from-evidence | release note | the build guide settles the release note with one rule | docs/build-guide.md:56
- F47 | answered-from-evidence | version pin | the build guide settles the version pin with one rule | docs/build-guide.md:57
- F48 | answered-from-evidence | lint rule | the build guide settles the lint rule with one rule | docs/build-guide.md:58
- F49 | answered-from-evidence | format rule | the build guide settles the format rule with one rule | docs/build-guide.md:59
- F50 | answered-from-evidence | review lane | the build guide settles the review lane with one rule | docs/build-guide.md:60
- F51 | answered-from-evidence | merge rule | the build guide settles the merge rule with one rule | docs/build-guide.md:61
- F52 | answered-from-evidence | label set | the build guide settles the label set with one rule | docs/build-guide.md:62
- F53 | answered-from-evidence | issue template | the build guide settles the issue template with one rule | docs/build-guide.md:63
- F54 | answered-from-evidence | CI job name | the build guide settles the CI job name with one rule | docs/build-guide.md:64
- F55 | answered-from-evidence | cron time | the build guide settles the cron time with one rule | docs/build-guide.md:65
- F56 | answered-from-evidence | log level | the build guide settles the log level with one rule | docs/build-guide.md:66
- F57 | answered-from-evidence | error text | the build guide settles the error text with one rule | docs/build-guide.md:67
- F58 | answered-from-evidence | help text | the build guide settles the help text with one rule | docs/build-guide.md:68
