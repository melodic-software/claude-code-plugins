# Share one cool-down rule and file contract for agent-side GitHub reads

- Status: accepted
- Date: 2026-11-29
- Related: [`lib/gh-reads.sh`](../../lib/gh-reads.sh) and its test;
  [`rate-guard.vectors.json`](../../.github/actions/log-api-budget/rate-guard.vectors.json);
  [`babysit_gh.py`](../../plugins/source-control/skills/babysit-prs/scripts/babysit_gh.py)
  `evaluate_rate_response`; ADR 0019 (generated copies)

## Context

Agent-side scripts and the owner's hub CLI (ghx, outside this repository) share one owner token,
whose REST pool ran out twice on 2026-11-28 to 29. Each wrapper decided on its own when a
rate-limit answer stops further calls, and the hub and hub alerts read the cool-down from a file
this repository writes. That file and the rule behind it are read outside the repository, so
changing either later breaks readers we cannot update in the same pull request.

`rate-guard.vectors.json` already pins the rule that `rate-guard.mjs` and `babysit_gh.py` follow in
CI: which answer latches, which pool it cools down, until when, and when a cool-down is a server
error.

## Decision

1. **One rule definition.** `rate-guard.vectors.json` defines the rule. `lib/gh-reads.sh`'s
   `decide` passes every vector in its `vectors` list, run by `lib/gh-reads.test.sh` with the
   vectors' own fallbacks. The owner token's values are parameters of that rule, not a second
   rule: a cool-down with no Retry-After and no usable reset lasts 900 s (61 s for the search and
   code_search pools), and every cool-down is capped at 3600 s.
2. **Cool-downs per pool.** A primary limit cools down its own pool (core, graphql, search,
   code_search); a secondary limit, a Retry-After, or a refusal whose pool cannot be read cools
   down every pool. One cool-down event writes one epoch to every file it touches, and leaves a
   file that already names a later epoch.
3. **A repeated secondary limit doubles.** `<state_dir>/secondary-last` stores `<set epoch>
   <seconds>`. A secondary limit arriving within 3600 s after the stored cool-down ended cools down
   for twice that cool-down, capped. One arriving while the stored cool-down still runs is the
   same event seen by another in-flight call: it neither doubles nor rewrites the file.
4. **The file contract.** `<state_dir>/cooldown-<pool>[-<host>][-<token key>]`, one line
   `<until epoch> <tag>`; a server-error cool-down (a 5xx with Retry-After and no rate-limit sign)
   ends its tag in `_server-error`. A `\r` is stripped before parsing. A file that does not parse
   fails closed (exit 75, message containing `rate limit`) until it is `cooldown_cap_s` old, when
   it counts as expired. Until every copy reads the per-pool files, each cool-down is also written
   to the single `cooldown[-host][-token key]` file older copies read, as `<until epoch> <tag>
   <pool>` (`all` for every pool): older copies read the first field and cool down every pool, and
   newer copies skip a line with that third field, since its pool file already records it. A
   two-field line there, from an older copy, cools down every pool. The `cooldown_file` setting
   (concern `github-access`, set per machine) replaces the per-pool files with one file in the
   two-field format, so a host whose other tools write the same file (the hub's `owner-token-stop`)
   shares one cool-down: there every pool cools down together, which (c) declines as the default.
5. **A caller's own entry.** `gh-reads.sh --gate -- <gh argv>` exits 0 or 75 without calling gh,
   for any command, writes included. `gh-reads.sh --record RC ERRFILE [HEADERSFILE] [BODYFILE] --
   <gh argv>` applies the rule to an answer the caller already has: the argv gives the host and the
   pool, BODYFILE a GraphQL refusal sent with HTTP 200.
6. **Writes go through the same guard.** A write sent through the module waits out a cool-down
   (exit 75), is logged, and starts a cool-down when refused. It is never sent conditionally or
   cached. It stays a literal `gh` command at its call site.
7. **A server error has its own doubling chain.** A server-error cool-down lasts at least
   `cooldown_server_floor_s` (60 s) or the Retry-After, whichever is later. A new one within 3600 s
   of the last one's start doubles that one's length, up to `cooldown_server_cap_s` (900 s).
   One arriving while the last still runs only extends it to a later Retry-After.
   `<state_dir>/server-error-last` stores `<start epoch> <seconds> <until epoch>`.
   `GHX_SE_PASS=1` lets one call through a server-error cool-down, never a rate-limit one. So a
   live rate-limit cool-down always carries a rate-limit tag: a rate limit inside a longer
   server-error cool-down re-tags it, and a server error over a live rate-limit cool-down keeps
   that cool-down's tag.

The owner set items 2 and 3 on 2026-11-29 (10:10 AM and 10:47 AM EST, relayed by the GitHub
Support session). Items 6 and 7 bring the hub CLI's remaining rules into the module, so the module
is the one engine (owner, 2026-12-02); the server-error values are the hub's.

## Alternatives considered

- **(a) Each implementation keeps its own rule.** The bash, Python, Node and hub copies had already
  drifted (different pools, different fallbacks, one that kept sending after a refusal). Not chosen.
- **(b) Remove `babysit_gh.py`'s rule and have it call `gh-reads.sh`.** It also runs in CI on job
  and App tokens, where the CI stop file is the contract. Not chosen: it keeps its vector-pinned
  rule, and agent-side runs call the module.
- **(c) One cool-down file for every pool.** A search limit would stop core reads for no reason. Not
  chosen; a reader that wants one file can point every pool's file at it.

## Consequences

- A rule change lands in the vectors first, and all three implementations fail their tests until
  they follow it.
- A corrupt cool-down file stops reads for up to an hour rather than letting them through.
- The CI stop file (`$RUNNER_TEMP/api-budget/stop`) is untouched; `stop_files` and the other
  vector lists stay CI's.
- Recheck when GitHub changes its rate-limit headers or answers, or the hub stops reading these
  files.
