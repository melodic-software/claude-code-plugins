---
bump: patch
---

### Fixed

- `ready` no longer holds a pull request in draft for a verify failure that predates it. `verify-gate.sh run --head <sha> --base <commit-ish> [--dir <tree>] -- <command>` runs the gate's command in the PR worktree and records the result itself; on a failure it runs the same command in a throwaway worktree at the merge-base and records `base-fail` when the same set of tests fails there, compared by the failing test names the output gives (TAP, pytest, go, Pester, dotnet, spec reporters, this repository's test helpers) or, when neither run names one, by the same exit status. `check` lets `base-fail` through and prints one line naming the base commit and the failing tests, which the ready report carries. A new failing test, a base that fails tests the head does not (such as a base worktree missing its setup), a base that passes, or a base that cannot be checked out still records `fail`, and `base-fail` cannot be recorded by hand.
