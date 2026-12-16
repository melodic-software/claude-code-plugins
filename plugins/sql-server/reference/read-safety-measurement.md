# Read-safety and topology measurement

[ADR 0086](../../../docs/adr/0086-bound-the-sql-server-read-tier-by-a-read-only-principal-and-fixed-registrations.md)
sections 1 and 4 left the read-control defaults and the process topology provisional until a
measurement against a local container with a concurrent writer. This file records that
measurement and the defaults chosen from it.

## How to rerun

On a Linux host with Docker and Node.js 22.20 or later, from `plugins/sql-server`:

```bash
npm ci --ignore-scripts --no-audit --no-fund
node scripts/measure-read-safety.mjs --old-ref <commit> [--image <tag>] [--doc <path>] [--runs <n>] [--old-root <dir>]
```

`--old-ref` is required: the commit whose server the per-call overhead row runs as its old arm,
such as the commit just before the change being measured. That commit must already have the
`src/main.mjs` and `src/kernel/config/registration.mjs` layout, which the old arm imports. The script extracts that commit's
`plugins/sql-server` source with `git archive` into a temporary directory and installs its
dependencies there; `--old-root` names a directory already holding that extraction instead.

The script starts a SQL Server Linux container under a generated name with `--memory 2g`, bound to
`127.0.0.1` on a free port, with an SA password generated for the run and never written or
printed. It creates a 200000-row table and a login that is a member of `db_datareader` only, runs
every scenario, runs the topology table `--runs` times (default 3), rewrites the block between the
results markers below, and removes the container. It exits 0 when every scenario ran.

The container's TLS certificate is self-signed, and the executor keeps `encrypt` on without
`trustServerCertificate`. The script therefore hands the executor a `tedious` whose `Connection`
sets `trustServerCertificate`; every other line of the executor and the stdio server runs as
shipped. The scenarios call the executor directly, so a statement the reject list would refuse
(`BEGIN TRAN`) can test the `@@TRANCOUNT` guarantee, and a lock timeout of `-1`, which the config
schema refuses, can serve as the no-control baseline.

## Chosen defaults

| Setting | Default | Basis |
|---|---|---|
| `requestTimeoutMs` | 30000 | Reads without contention finish well inside it (row cap and topology tables), so it only stops a runaway query. In the read-controls table each request timeout cancels within tens of milliseconds of its value and leaves no transaction open |
| `lockTimeoutMs` | 5000 | In the read-controls table each lock timeout ends the read within tens of milliseconds of its value and leaves no transaction open. The isolation table shows a `READ COMMITTED` reader barely holds up a writer, so the value mainly sets how long the agent waits; 5000 ms is well above the writer's slowest update in the topology table |
| `rowCap` | 1000 | The row-cap table shows a capped read returning faster than the full 200000 rows, with no transaction left open. The server process reads the rows itself and cancels at the cap, so no client can pause the stream while locks are held (`src/kernel/session/session.mjs`, `run`) |
| `isolation` | READ COMMITTED | The isolation table: a writer waits a few milliseconds on a `READ COMMITTED` reader transaction, and the full hold under `REPEATABLE READ` and `SERIALIZABLE` |
| `POOL_MAX` | 2 | The topology table: peak agent sessions are exactly 2 per busy process, so a pool of 2 bounds each session's load on the server. The default for `connection.poolMax` |
| `IDLE_TIMEOUT_MS` | 120000 | The default for `connection.idleTimeoutMs`. Microsoft's Azure SQL connection guidance recycles idle pooled connections well inside the gateway's 30-minute idle close ([troubleshoot connectivity](https://learn.microsoft.com/en-us/azure/azure-sql/database/troubleshoot-common-connectivity-issues)); for SQL Server 2019 and 2022 the value is judgment, since an idle session there holds no locks |
| `MAX_LIFETIME_MS` | 300000 | The default for `connection.maxLifetimeMs`, checked when a connection is checked out or returned, never by a timer that opens one. Basis: Azure SQL gateway and maintenance moves end long-lived connections ([maintenance](https://learn.microsoft.com/en-us/azure/virtual-machines/maintenance-and-updates)); for SQL Server it is judgment |
| `CONNECT_TIMEOUT_MS` | 15000 | The default for `connection.connectTimeoutMs`, per attempt: the driver's own default, and the figure Microsoft's connection guidance uses ([connection resiliency](https://learn.microsoft.com/en-us/sql/connect/jdbc/connection-resiliency)). A serverless database resuming from pause may need more; raise it there |
| `ENCRYPT` | mandatory | The default for `connection.encrypt`: TLS after the prelogin, which every supported server accepts; `strict` needs SQL Server 2022 or later (judgment) |
| `DEADLOCK_PRIORITY` | LOW | The default for `limits.deadlockPriority`: in a deadlock the agent's read is the victim, not the application's work (judgment, matching the read guard the plugin replaces) |
| `MAX_RESULT_CHARS` | 50000 | The default for `limits.maxResultChars`: Claude Code saves a tool result longer than this many characters to a file instead of showing it ([MCP output limits](https://code.claude.com/docs/en/mcp#mcp-output-limits-and-warnings)) |
| `RETRY_MAX_RETRIES` | 1 | The default for `retry.maxRetries`: one retry of a read's connect, so an expensive read never runs twice and a call stays inside its budget ([configurable retry logic](https://learn.microsoft.com/en-us/sql/connect/ado-net/configurable-retry-logic)) |
| `RETRY_BASE_DELAY_MS` | 5000 | The default for `retry.baseDelayMs`: Microsoft's transient-fault guidance waits at least 5 seconds before the first retry, 10 seconds after error 40501 ([troubleshoot connectivity](https://learn.microsoft.com/en-us/azure/azure-sql/database/troubleshoot-common-connectivity-issues)) |
| `RETRY_MAX_DELAY_MS` | 60000 | The default for `retry.maxDelayMs`: the same guidance caps the delay at 60 seconds |
| `BREAKER_FAILURE_THRESHOLD` | 5 | The default for `breaker.failureThreshold`, consecutive connect failures (judgment; [circuit breaker pattern](https://learn.microsoft.com/en-us/azure/architecture/patterns/circuit-breaker)) |
| `BREAKER_BREAK_MS` | 30000 | The default for `breaker.breakMs`, doubled after each failed trial (judgment, after the same pattern) |
| `BREAKER_MAX_BREAK_MS` | 300000 | The default for `breaker.maxBreakMs` (judgment) |
| `SECRET_COMMAND_TIMEOUT_MS` | 8000 | The default `timeoutMs` of a `command` secret reference: the bound the server the plugin replaces put on a secret store fetch (judgment from its observed behavior) |
| `SECRET_CACHE_ACL_TIMEOUT_MS` | 20000 | On Windows, how long each `icacls` or PowerShell step that sets or checks the secret cache's owner-only access may run: PowerShell alone took up to about a second to start on the machine the cache was built on, so the bound only stops a hung step (judgment) |
| `PREVIEW_TOKEN_LIFETIME_MS` | 600000 | The default `write.previewTokenLifetimeMs`: how long a token from `preview_write` stays good, the lifetime the server the plugin replaces gave its preview tokens (judgment from its observed behavior) |
| `SECRET_COMMAND_MAX_STDOUT_BYTES` | 65536 | The default `maxStdoutBytes` of a `command` secret reference: far above a password or token, still a small bound on what one helper can make the server hold (judgment) |
| `SCRIPT_MAX_BYTES` | 262144 | The default `scripts.maxBytes`, in UTF-8 bytes: the size cap of the script tier the plugin replaces, about six times the largest script it ran (judgment from its observed behavior) |
| `SCRIPT_TOKEN_LIFETIME_MS` | 600000 | How long a `script_dry_run` token stays good, the lifetime the script tier the plugin replaces gave its tokens (judgment from its observed behavior) |
| `SCRIPT_BATCH_TIMEOUT_MS` | 15000 | The default `scripts.limits.batchTimeoutMs`: the per-batch bound of the script tier the plugin replaces (judgment from its observed behavior). Measured on 2026-12-02 in the SQL Server 2022 container over four runs of the S102 case (`integration/read-path.mjs`): a batch past a 1500 ms timeout ended its call 48 to 74 ms late, cancel and probes included. The case checks the call ends within the timeout plus the time a one-statement dry run takes in the same run plus 500 ms |
| `SCRIPT_TOTAL_MS` | 60000 | The default `scripts.limits.totalMs`: the whole-run bound of the script tier the plugin replaces (judgment from its observed behavior). Measured in the same four runs: a run needing longer than a 4000 ms bound ended 27 to 37 ms past it, checked against the same slack |
| `SCRIPT_LOCK_TIMEOUT_MS` | 3000 | The default `scripts.limits.lockTimeoutMs`: the lock wait of the script tier the plugin replaces, shorter than the read default because a dry run holds its locks until it rolls back (judgment). Measured in the same four runs: a blocked UPDATE under a 500 ms lock timeout ended with error 1222 after 548 to 568 ms |
| `BEFORE_IMAGE_RETENTION_DAYS` | 30 | The default `audit.beforeImageRetentionDays`: how many days write before-image files stay in the audit directory before pruning, matching the 30-day retention of the server the plugin replaces (judgment; ADR 0086 amendment L) |

The basis above cites the tables in Results by name rather than by figure, so a rerun that moves the
numbers leaves it accurate. If a rerun breaks one of these statements, revisit the chosen row.

Topology: one stdio server process per registration per client session stays the default.
Connections grow by exactly `POOL_MAX` per busy process. The waiting-tasks table attributes every
task that waited on another session, by waiter, blocker, whether the blocker was itself waiting,
and wait class, and the worst-case line under it sums them over the runs. The guarantee it checks
is bounded blocking, not none: Microsoft documents that with `READ_COMMITTED_SNAPSHOT` off a
`READ COMMITTED` read takes shared locks, releasing each row lock before the next row
([SET TRANSACTION ISOLATION LEVEL](https://learn.microsoft.com/en-us/sql/t-sql/statements/set-transaction-isolation-level-transact-sql)),
so a writer can wait on it, and that the lock timeout limits how long a statement waits for a lock
([SET LOCK_TIMEOUT](https://learn.microsoft.com/en-us/sql/t-sql/statements/set-lock-timeout-transact-sql)).
The request timeout, plus the time the server takes to act on the cancel (the forced-timeout line
below shows both), ends the read and any wait it causes. This rests on each read running in
autocommit with `XACT_ABORT ON`, since a cancel ends the batch but not an explicit transaction
([blocking](https://learn.microsoft.com/en-us/troubleshoot/sql/database-engine/performance/understand-resolve-blocking));
the forced-timeout lines and the two raw-session rows of the read-controls table show it here.
The topology check line says less than the tables: a call whose lock wait hits the lock timeout,
or that runs past the request timeout, fails and ends the run before any results are written, so a
written PASS shows no single lock wait reached the lock timeout and every call returned within the
request timeout (the lock timeout limits each lock wait, not a call's length), and the line itself
can fail only on a transaction left open. Whether reads held anyone
up, and for how long, is the waiting-tasks table and the worst-case line; no limit on how long a
writer may wait is set or checked. A
waiting task whose blocker SQL Server cannot identify can show a `blocking_session_id` of 0
([sys.dm_exec_requests](https://learn.microsoft.com/en-us/sql/relational-databases/system-dynamic-management-views/sys-dm-exec-requests-transact-sql)),
so the table does not count it. The table-level lock count in the worst-case line is the
escalation check: the locking guide starts escalation at 5,000 locks taken by one statement on one
table reference and does not say whether locks already released count
([locking guide](https://learn.microsoft.com/en-us/sql/relational-databases/sql-server-transaction-locking-and-row-versioning-guide)),
so this measurement shows escalation did not happen here, not that it cannot. Compare the writer's
slowest update in the topology table with its longest wait on an agent session in the worst-case
line: any part of the slowest update that the waiting-tasks table does not show as a wait on an
agent session was not a wait on a lock a read held, within one sampling interval. Which other
resource it waited on (CPU, memory, I/O) this run does not record. Three runs is a judgment: SPEC
CPU2017 accepts three runs per benchmark ([run rules](https://www.spec.org/cpu2017/Docs/runrules.html)),
and no source read sets a count for a pass-or-fail bound check; three runs show the worst case,
not the spread. Nothing measured here calls for a shared process (ADR 0086 section 4); recheck if
a consumer runs many concurrent sessions against one shared server.

The forced timeouts below ran with the shipped defaults: `grep -c 'open transactions after
timeout: 0'` on this file counts them. The baseline rows show what the discard rule prevents: a
session cancelled inside a transaction with `XACT_ABORT OFF` and kept open still holds one.
Through `query`, a statement that opens a transaction fails with SQL Server's error 266 when
`sp_executesql` returns, so the executor discards the connection on the error path; the
`@@TRANCOUNT` check after the statement is a backstop this run did not reach.

## Results

<!-- BEGIN GENERATED: measure-read-safety-results. Run node plugins/sql-server/scripts/measure-read-safety.mjs -->
Run on 2026-12-02 by `scripts/measure-read-safety.mjs` against `mcr.microsoft.com/mssql/server:2025-CU10-ubuntu-24.04`
(`sha256:245f6b1c8903edae52cb20fa31419cefcde1a49938bb8c3447099011fc871ca3`), SQL Server 17.0.5035.5 Enterprise Developer Edition (64-bit), in a container capped at 2 GB.
Database `measure`: 200000 rows; READ_COMMITTED_SNAPSHOT off,
accelerated database recovery off, optimized locking off.
Reads run as `measure_reader`, a member of `db_datareader` only.

### Read controls while a writer holds a row lock for 8000 ms

| Reader | Lock timeout (ms) | Request timeout (ms) | Outcome | Blocked (ms) | Lock-wait samples | Open transactions after |
| --- | --- | --- | --- | --- | --- | --- |
| executor, no lock or request timeout | -1 | none | returned | 8018 | 62 | 0 |
| executor, lock timeout only | 500 | none | lock timeout (error 1222) | 698 | 4 | 0 |
| executor, lock timeout only | 1000 | none | lock timeout (error 1222) | 1199 | 8 | 0 |
| executor, lock timeout only | 2000 | none | lock timeout (error 1222) | 2193 | 16 | 0 |
| executor, lock timeout only | 5000 | none | lock timeout (error 1222) | 5198 | 40 | 0 |
| executor, request timeout only | -1 | 1000 | request timeout | 1178 | 8 | 0 |
| executor, request timeout only | -1 | 3000 | request timeout | 3171 | 24 | 0 |
| raw session in BEGIN TRAN, XACT_ABORT OFF, cancelled at 2000 ms, kept open | -1 | 2000 (client cancel) | cancelled | 2017 | - | 1 |
| raw session in BEGIN TRAN, XACT_ABORT ON, cancelled at 2000 ms, kept open | -1 | 2000 (client cancel) | cancelled | 2015 | - | 0 |

### A statement that opens a transaction (sent past the reject list)

| Reader | Outcome | Open transactions after |
| --- | --- | --- |
| raw session, connection kept | returned | 1 |
| executor (statement fails with error 266, connection discarded) | error: Transaction count after EXECUTE indicates a mismatching number of BEGIN and COMMIT statements. Previous count = 0, current count = 1. | 0 |

### Pinned isolation: writer wait on a reader transaction held 3000 ms

| Reader isolation | Writer waited (ms) |
| --- | --- |
| READ COMMITTED | 9 |
| REPEATABLE READ | 3012 |
| SERIALIZABLE | 3019 |

### Row cap: `SELECT id, payload` over 200000 rows, no contention

| Row cap | Rows returned | Truncated | Call (ms) | Open transactions after |
| --- | --- | --- | --- | --- |
| 100 | 100 | true | 182 | 0 |
| 1000 | 1000 | true | 182 | 0 |
| 10000 | 10000 | true | 253 | 0 |
| none | 200000 | false | 846 | 0 |

Guard overhead: a `SELECT 1` averages 6.92 ms through the executor (guard batch, statement,
`@@TRANCOUNT` check) and 2.15 ms on a raw session, over 50 calls on a pooled connection.

### Forced timeouts at the shipped defaults (request 30000 ms, lock 5000 ms, row cap 1000)

- Writer holds a row lock 10000 ms: lock timeout (error 1222) after 5213 ms; open transactions after timeout: 0
- A cross join that runs past the request timeout: request timeout after 30347 ms; open transactions after timeout: 0

### Process topology: N stdio server processes, 4 concurrent `query` calls each, pool max 2, idle close 120000 ms

A writer updates one random row in autocommit every 20 ms throughout. The whole table ran 3 times.

| Run | Processes | Calls | Peak agent sessions | Call median (ms) | Call max (ms) | Wall (ms) | Writer max (ms) | Open transactions after |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 1 | 1 | 4 | 2 | 5827 | 5846 | 6439 | 132 | 0 |
| 1 | 2 | 8 | 4 | 6286 | 9499 | 10044 | 125 | 0 |
| 1 | 4 | 16 | 8 | 11145 | 14062 | 14685 | 103 | 0 |
| 1 | 8 | 32 | 16 | 11399 | 16708 | 17350 | 147 | 0 |
| 2 | 1 | 4 | 2 | 4495 | 4505 | 4977 | 77 | 0 |
| 2 | 2 | 8 | 4 | 6138 | 7786 | 8289 | 91 | 0 |
| 2 | 4 | 16 | 8 | 9495 | 12837 | 13379 | 78 | 0 |
| 2 | 8 | 32 | 16 | 8912 | 13187 | 13757 | 147 | 0 |
| 3 | 1 | 4 | 2 | 4137 | 4168 | 4646 | 85 | 0 |
| 3 | 2 | 8 | 4 | 5575 | 7844 | 8372 | 94 | 0 |
| 3 | 4 | 16 | 8 | 9317 | 12960 | 13475 | 125 | 0 |
| 3 | 8 | 32 | 16 | 10903 | 15985 | 16630 | 322 | 0 |

### Waiting tasks in the topology runs, by waiter and blocker

Sampled every 50 ms from `sys.dm_os_waiting_tasks`, for the agent sessions and the writer. A task counts when its
`blocking_session_id` is set and not 0. Longest wait is the largest `wait_duration_ms` a sample saw, so it can
trail the true wait by up to one sampling interval. Blocker waiting says whether the blocker was itself waiting on
another session at that sample: a request queued behind a waiting one names it as blocker, so such a wait is
not counted as caused by the blocker. A negative `blocking_session_id` (an owner SQL Server cannot name) and a
session's own parallel tasks are classed apart, not as blocking by another session.

| Run | Processes | Waiter | Blocker | Blocker waiting | Wait class | Wait types | Peak waiting tasks | Longest wait (ms) |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 1 | 1 | agent | same session | no | other | CXCONSUMER | 21 | 93 |
| 1 | 1 | agent | same session | yes | other | CXCONSUMER | 21 | 20 |
| 1 | 1 | agent | writer | no | lock | LCK_M_S | 1 | 57 |
| 1 | 1 | agent | same session | yes | lock | LCK_M_S | 2 | 28 |
| 1 | 2 | agent | same session | no | other | CXCONSUMER, CXSYNC_CONSUMER, CXSYNC_PORT | 64 | 170 |
| 1 | 2 | agent | same session | yes | other | CXCONSUMER | 13 | 22 |
| 1 | 2 | agent | writer | no | lock | LCK_M_S | 1 | 20 |
| 1 | 2 | agent | same session | yes | lock | LCK_M_S | 6 | 10 |
| 1 | 4 | agent | same session | no | other | CXCONSUMER, CXSYNC_CONSUMER, CXSYNC_PORT | 65 | 2834 |
| 1 | 4 | agent | writer | no | lock | LCK_M_S | 1 | 32 |
| 1 | 4 | agent | same session | yes | other | CXCONSUMER, CXSYNC_PORT | 26 | 1866 |
| 1 | 4 | agent | same session | yes | lock | LCK_M_S | 9 | 28 |
| 1 | 4 | agent | agent | yes | lock | LCK_M_S | 2 | 14 |
| 1 | 4 | agent | same session | no | lock | LCK_M_S | 1 | 23 |
| 1 | 8 | agent | same session | no | other | CXCONSUMER, CXPACKET, CXSYNC_CONSUMER, CXSYNC_PORT | 68 | 237 |
| 1 | 8 | agent | agent | yes | lock | LCK_M_S | 9 | 49 |
| 1 | 8 | agent | writer | no | lock | LCK_M_S | 1 | 71 |
| 1 | 8 | agent | same session | yes | other | CXCONSUMER | 30 | 34 |
| 1 | 8 | agent | same session | yes | lock | LCK_M_S | 2 | 32 |
| 2 | 1 | agent | same session | no | other | CXCONSUMER, CXSYNC_CONSUMER, CXSYNC_PORT | 31 | 17 |
| 2 | 1 | agent | writer | no | lock | LCK_M_S | 1 | 32 |
| 2 | 1 | agent | same session | yes | other | CXCONSUMER | 21 | 5 |
| 2 | 1 | agent | agent | yes | lock | LCK_M_S | 2 | 18 |
| 2 | 1 | agent | same session | yes | lock | LCK_M_S | 1 | 1 |
| 2 | 2 | agent | same session | no | other | CXCONSUMER, CXSYNC_CONSUMER, CXSYNC_PORT | 33 | 73 |
| 2 | 2 | agent | same session | yes | other | CXCONSUMER | 27 | 29 |
| 2 | 2 | agent | agent | yes | lock | LCK_M_S | 4 | 71 |
| 2 | 2 | agent | writer | no | lock | LCK_M_S | 1 | 49 |
| 2 | 4 | agent | same session | no | other | CXCONSUMER, CXSYNC_CONSUMER, CXSYNC_PORT | 64 | 190 |
| 2 | 4 | agent | writer | no | lock | LCK_M_S | 1 | 41 |
| 2 | 4 | agent | same session | yes | lock | LCK_M_S | 1 | 2 |
| 2 | 4 | agent | same session | yes | other | CXCONSUMER | 9 | 8 |
| 2 | 8 | agent | same session | no | other | CXCONSUMER, CXSYNC_CONSUMER, CXSYNC_PORT | 71 | 216 |
| 2 | 8 | agent | agent | yes | lock | LCK_M_S | 3 | 7 |
| 2 | 8 | agent | writer | no | lock | LCK_M_S | 1 | 23 |
| 2 | 8 | agent | same session | yes | other | CXCONSUMER | 11 | 25 |
| 2 | 8 | agent | same session | yes | lock | LCK_M_S | 1 | 14 |
| 3 | 1 | agent | same session | no | other | CXCONSUMER | 16 | 17 |
| 3 | 1 | agent | same session | yes | other | CXCONSUMER | 16 | 3 |
| 3 | 1 | agent | same session | yes | lock | LCK_M_S | 4 | 35 |
| 3 | 1 | agent | writer | no | lock | LCK_M_S | 1 | 38 |
| 3 | 1 | agent | agent | yes | lock | LCK_M_S | 1 | 9 |
| 3 | 2 | agent | same session | no | other | CXCONSUMER | 29 | 67 |
| 3 | 2 | agent | same session | yes | other | CXCONSUMER | 4 | 45 |
| 3 | 2 | agent | agent | yes | lock | LCK_M_S | 2 | 35 |
| 3 | 2 | agent | same session | yes | lock | LCK_M_S | 2 | 21 |
| 3 | 2 | agent | writer | no | lock | LCK_M_S | 1 | 38 |
| 3 | 4 | agent | same session | no | other | CXCONSUMER, CXSYNC_PORT | 31 | 91 |
| 3 | 4 | agent | writer | no | lock | LCK_M_S | 1 | 41 |
| 3 | 4 | agent | same session | yes | other | CXCONSUMER | 7 | 57 |
| 3 | 4 | agent | same session | yes | lock | LCK_M_S | 4 | 27 |
| 3 | 8 | agent | same session | no | other | CXCONSUMER, CXSYNC_CONSUMER, CXSYNC_PORT | 55 | 98 |
| 3 | 8 | agent | same session | yes | other | CXCONSUMER | 7 | 25 |
| 3 | 8 | agent | writer | no | lock | LCK_M_S | 1 | 31 |
| 3 | 8 | agent | same session | yes | lock | LCK_M_S | 6 | 32 |
| 3 | 8 | agent | agent | no | lock | LCK_M_S | 1 | 15 |

Worst case over 3 runs: writer max 322 ms; longest wait the writer spent on an agent session
0 ms (0 ms on one not itself waiting); longest wait any session spent on an agent
session 71 ms (15 ms on one not itself waiting); longest agent lock wait 71 ms; open
transactions after a topology run 0; table-level locks an agent session held at once
0. Median over the runs of the writer's slowest update, by process count: 1: 85 ms, 2: 94 ms, 4: 103 ms, 8: 147 ms.
3 runs show the worst case; they support no estimate of run-to-run spread.

Topology check: PASS. No agent lock wait reached the lock timeout (5000 ms), every call returned within the request timeout (30000 ms), and no transaction was left open. How long anyone waited is the worst-case line above.

### One process serving K environments, 4 concurrent `query` calls each, pool max 2 per environment

The same writer runs throughout. Each environment has its own pool; the rows ran in the same runs as the table above.

| Run | Environments (K) | Calls | Peak agent sessions | K x pool max | Call median (ms) | Call max (ms) | Wall (ms) | Writer max (ms) | Open transactions after |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 1 | 1 | 4 | 2 | 2 | 4918 | 4936 | 5431 | 116 | 0 |
| 1 | 2 | 8 | 4 | 4 | 6931 | 9200 | 9868 | 144 | 0 |
| 1 | 4 | 16 | 8 | 8 | 10044 | 12942 | 13490 | 154 | 0 |
| 2 | 1 | 4 | 2 | 2 | 3684 | 3712 | 4220 | 78 | 0 |
| 2 | 2 | 8 | 4 | 4 | 6378 | 8062 | 8568 | 95 | 0 |
| 2 | 4 | 16 | 8 | 8 | 8341 | 11069 | 11566 | 116 | 0 |
| 3 | 1 | 4 | 2 | 2 | 4806 | 4813 | 5408 | 109 | 0 |
| 3 | 2 | 8 | 4 | 4 | 5774 | 8291 | 8808 | 99 | 0 |
| 3 | 4 | 16 | 8 | 8 | 10740 | 13163 | 13687 | 135 | 0 |

K-environment check: PASS. Every run's peak agent sessions equal K x pool max, no agent lock wait reached the lock timeout (5000 ms), every call returned within the request timeout (30000 ms), and no transaction was left open.

Writer comparison over 3 runs (reported, not gated; the gate is a quiet-host rerun): K=1 median writer max 109 ms against 1 separate processes' largest 132 ms (holds); K=2 median writer max 99 ms against 2 separate processes' largest 125 ms (holds); K=4 median writer max 135 ms against 4 separate processes' largest 125 ms (exceeds).

### Query hints: `maxDop` 1 and `maxGrantPercent` 5 against a without-hints baseline

Each call runs a parallel sort through a server process; `sys.dm_exec_query_memory_grants` is sampled every 20 ms while it runs.
Each arm and run sends its own statement text, so memory-grant and DOP feedback on one cannot shrink another. Cap is
ceil(maxGrantPercent / 100 x the resource pool's `max_memory_kb`); `MaxQueryMemory` is read from the in-flight plan.

| Run | Arm | Samples | Max dop | Max requested (KB) | Required (KB) | Ideal (KB) | Max granted (KB) | Pool max_memory_kb | Cap (KB) | MaxQueryMemory (KB) |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 1 | baseline | 11 | 32 | 248808 | 103944 | 624392 | 248808 | 1316848 | 65843 | 248808 |
| 1 | hinted | 31 | 1 | 12440 | 3224 | 130560 | 12440 | 1316848 | 65843 | 248808 |
| 2 | baseline | 17 | 32 | 245128 | 103944 | 624392 | 245128 | 1297160 | 64858 | 245128 |
| 2 | hinted | 31 | 1 | 12088 | 3224 | 130560 | 12088 | 1278928 | 63947 | 241888 |
| 3 | baseline | 6 | 32 | 241872 | 103944 | 624392 | 241872 | 1278928 | 63947 | 241872 |
| 3 | hinted | 31 | 1 | 12120 | 3224 | 130560 | 12120 | 1278928 | 63947 | 242408 |

Hints check: PASS. All 93 hinted samples had dop at most 1 and requested_memory_kb at most max(required_memory_kb, cap); the baseline reached dop above 1 with requested_memory_kb above the cap.

### Per-call overhead: `SELECT 1` through the old executor and through the new server

Old arm: the executor at 685534f43f, extracted with git archive into a temporary directory with its own dependencies.
New arm: this tree's server handling `tools/call` in process. 50 calls per arm per run on one pooled connection each, in
alternating blocks of 10. The microbenchmark row runs each tree's `tools/call` path over an executor with no I/O, 20000 calls a round.

| Run | Old (ms per call) | New (ms per call) | New minus old (ms) |
| --- | --- | --- | --- |
| 1 | 6.450 | 6.538 | 0.088 |
| 2 | 6.865 | 7.203 | 0.337 |
| 3 | 6.123 | 6.283 | 0.160 |
| microbenchmark (us per call, no I/O) | 9.90 | 11.44 | 1.54 |

Overhead comparison over 3 runs (reported, not gated; the gate is a quiet-host rerun): new mean minus old mean 0.195 ms; largest difference between two old-arm runs 0.743 ms (within it).
<!-- END GENERATED: measure-read-safety-results -->
