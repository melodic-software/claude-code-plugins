---
bump: patch
---

### Fixed

- `ready` no longer holds a pull request in draft for a verify failure that predates it. `verify-gate.sh run --head <sha> [--base <commit-ish>] [--dir <tree>] -- <command>` runs the gate's command in the PR worktree and records the result itself. With `--base`, a failure is run again in a throwaway worktree at the merge-base, and records `base-fail` only when both runs exit with the same status and fail the same tests: the same sorted list of failing test names, duplicates included, from the output forms the gate reads (TAP, pytest, go, Pester, dotnet, spec reporters, `FAIL: [n] name`, `FAIL <name> (exit N)` compared with its exit; a nameless TAP failure counts as `<unnamed>`). An exit of 128 and above records `fail`. When neither run names a test, the logs must match after normalizing tree paths, shas, `<n>ms`/`<n>s` durations and color codes, and an exit of 2, 126 or 127, or a head log with nothing in it, records `fail`. `check` lets `base-fail` through and prints one line naming the base commit, the failing tests and each test's head and base detail. Without `scripts/check-affected.sh`, `ready` runs the §1.5 commands as named steps that all run and print `FAIL <step> (exit N)`; with it, the gate takes no `--base`, since that script checks only the diff. Anything else records `fail`, and `base-fail` cannot be recorded by hand.
