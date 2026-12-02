# lanes: per-cycle deterministic scripts

Two lane-cycle mechanics need no reasoning, so they are scripted here and a lane
prompt references the script instead of re-deriving the work every cycle. Both
follow `lane-launcher.sh`'s conventions (jq CRLF wrapper, flags and exit codes in
`--help`, explicit exit codes).

- **`scripts/machine-behavior.sh`**. Emits the lane's MACHINE-BEHAVIOR block (gh
  identity, clone path, worktree inventory, installed plugin versions) as a
  verbatim-printable text block. Pure environment inspection: it emits only
  mechanically unambiguous facts and deliberately does not compute "deviations
  from standing rules". That stays a model judgment made by reading these facts
  against the prose rules. Plugin versions are the installed runtime versions,
  which per [context/refresh.md](refresh.md) can lag repo HEAD mid-session
  (the honest number for a running lane). `--plugin <id>` (repeatable) scopes the
  block to the plugins a lane runs.

- **`scripts/telemetry-upsert.sh`**. Maintains exactly one marker-identified
  telemetry comment on a tracking issue, editing it in place instead of posting a
  second. Given `--issue N --marker STR --body-file PATH`, it writes a
  machine-detectable sentinel as the comment's first line, finds that sentinel
  across all comments and PATCHes it, adopting or creating a comment when none
  carries it. Pass `--app-slug '<lane-app-slug>'` on every call, so
  under a GitHub App installation token the adoption fallback reads comments
  written by `SLUG[bot]`; the script reads an empty or unrendered value as no
  slug. A body file must sit in this plugin's data dir, `<plugin-data>`,
  passed as `--body-dir`; any other dir, `/` or the home dir is refused, and a
  body generated in memory goes on stdin as `--body-file -`. Every body is leak
  scanned and withheld on a hit. With no resolvable
  write identity it writes nothing and exits 4. The marker grammar, the `<lane>@<instance>` writer-identity rule,
  the body-file containment and size limits, the pre-write and read-back checks,
  and every exit code are in the script's `--help`. Two rules the caller
  must follow: pass the body as file contents or on stdin (see "Never pass a body
  as an `@path` string" below), and lead the body with a telemetry key such as
  `lane:` rather than a GitHub @mention, because a body whose first line begins
  with `@` is rejected.

## Never pass a body as an `@path` string

**Applies to every telemetry or comment write a lane makes**. Through
`telemetry-upsert.sh` or through the `gh api` upsert a lane inlines, since an
installed plugin cannot invoke a sibling plugin's script.

Pass the body as file contents (`--body-file PATH`) or pipe it (`--body-file -`).
**Never interpolate an `@path` string into a body value**: we treat
`gh issue comment --body @path` and `gh api -f body=@path` as sending the literal text
`@path`. Read a body from a file with `gh issue comment --body-file` or
`gh api -F`/`--field key=@path`; which flags read a file is read live from the
[gh api](https://cli.github.com/manual/gh_api) and
[gh issue comment](https://cli.github.com/manual/gh_issue_comment) manual pages.

The failure is invisible from the outside: the comment's timestamp still
moves, so any check keying on `updatedAt` reads the lane as **fresh** while it
carries no data. (The reader `/work-items:morning-brief` (if enabled) is not that check: it parses `lane:` and `last-cycle:` out of the body, so a degraded comment makes
the lane vanish from its report rather than look healthy. What a degraded body
deceives is any consumer that keys on the comment's timestamp instead of reading
its body.)

`telemetry-upsert.sh` refuses such a body before it writes anything and re-reads
what landed afterward. An inlined upsert encodes three checks itself: a
pre-write gate (empty, leading `@`, not sentinel-prefixed, or under a 16-byte
payload floor measured below the sentinel line → skip the cycle, no API call), a
check of the write's own exit status (a failed write leaves the previous cycle's
body in place, which a read-back running regardless would accept), and a
post-write read-back of what the write stored. What an inline block does not
replicate: the 64 KiB cap, the body-file containment checks, retries, and this
script's distinct non-zero exit codes, an inline branch always exits 0 and
reports through stderr. It also inherits this script's own limits: a PATCH that
succeeds while storing the previous body still verifies, and the read-back proves
*some* well-formed telemetry is present, not *this* cycle's.
