---
bump: major
---

### Added

- Every agent-side gh call goes through `lib/gh-reads.sh`, with one call log and one cool-down format.

  `lib/gh.sh`, `babysit_gh.py` and `lib/gh-run.mjs` send every gh call through `lib/gh-reads.sh` except in CI (`RUNNER_TEMP` set), and `GHX_BIN` names the CLI binary in every path (a relative path resolves against the directory the script started in). `gh-reads.sh` writes only `gh-calls.v1.log` and only the per-pool cool-down files.

  **Breaking:** `SOURCE_CONTROL_GH`, `GHX_READ_WRAPPER` and the `github-access` key `read_wrapper` are removed; set `GHX_BIN` to run another CLI binary. The ten-column `gh-calls.log` and the single `cooldown[-host][-token key]` file are no longer written or read.

- route the tracker, morning-brief, merge-readiness and lane-PR-guard GitHub reads through the shared seam

  The four bash GitHub wrappers outside source-control now reach gh
  through lib/gh.sh, so outside CI every call runs lib/gh-reads.sh: the
  cool-down check, the call log, the ETag cache and the rate-limit stop.
  A cool-down (exit 75) reads as a rate limit to retry later in each.

  - merge-readiness _mg_api runs gh through a sibling gh.sh in a child
    bash, because timeout needs a command, not a function. Exit 75 sets
    MG_RATE_LIMITED (carried back from background reads) and the CLI
    answers UNCHECKED. The no-timeout watcher now kills the process tree,
    since the seam puts a layer between the watcher and gh.
  - merge-guard blocks a merge whose reads hit a cool-down instead of
    letting it run unchecked: before the seam those reads went to GitHub,
    so running unchecked here would have loosened the guard.
  - block-lane-pr-disable-auto lpd::gh runs gh through a sibling gh.sh;
    it already blocks on a failed author read and now names the rate
    limit.
  - The tracker's wit_run_gh and wit_gh_capture reads go through
    wit_gh_read: a gh shell function already defined (the api-budget
    wrapper in CI, which gh.sh would bypass, or a test's stub) runs as
    before; otherwise the seam, or plain gh for an adapter copy that
    sits outside the plugin. A cool-down exits 8, unavailable. Writes
    stay literal gh.
  - morning-brief sources the plugin's lib/gh.sh; gh_read reports a
    cool-down as an UNREADABLE rate-limit line; presence checks use
    gh_present, since command -v also finds the gh function.

  New generated copies: gh.sh, gh-reads.sh and resolve-convention-home.sh
  beside each merge-readiness.sh copy, and work-items/lib/gh.sh.

  Tests: each wrapper has a case proving the call goes through gh-reads
  outside CI and that a live cool-down reports a rate limit with no gh
  call. Guardrails and morning-brief tests pin RUNNER_TEMP. Tracker tests
  answer unwrapped calls and unset RUNNER_TEMP to avoid the CI wrapper,
  so they set GHX_STATE_DIR to an unwritable path, the documented "no
  writable state folder runs plain gh" path, now pinned by a
  gh-reads.test.sh case.

- send every tracker adapter read through the shared seam

  The GitHub adapter's remaining literal gh reads now go through
  wit_gh_read: the existence probe, the native-status and list-status
  annotations, the assignee re-read, the blocker close-reason query, the
  lease run-status read, get-statuses' trust file reads, the artifact
  list probes and the artifact download. target-repo.sh, a generated
  copy, runs after wit_gh_seam_on, so its reads take the seam too.
  Writes stay literal gh.

  Each caller keeps its handling, and the rate-limit message maps to
  exit 8 where the error is mapped. wit_gh_issue_exists collapses any
  failure to "no such issue", so a cool-down there now exits 8 instead
  of reading as a missing issue.

  common.test.sh proves the existence probe goes out with -i, gets a
  call-log row, and exits 8 under a live cool-down.
