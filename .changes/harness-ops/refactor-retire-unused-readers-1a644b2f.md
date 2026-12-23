---
bump: major
---

### Changed

- **Breaking:** `/harness-ops:changelog apply --ci` makes every row a handoff. It creates no branch, commits nothing and lists no branches in `ci-plan.json`, so a scheduled run files issues and opens no pull request. A correct row that is cited on both halves and re-checked gets the new kind `correct`.
- **Breaking:** `/harness-ops:inventory` reads the built-in commands, bundled skills, bundled workflows, tools and subagents from the Claude Code docs pages in every run, and reports each as a floor. `--builtins-only` replaces `--binary-only --docs`.
- `/harness-ops:audit-mod-posture` reads the built-in mods from the live mods docs page. Whether each is enabled, and its hooks and calls, are reported as unknown.
- `/harness-ops:audit-native-overlap detect` compares against the documented built-in names. The docs do not say who can invoke a command, bundled skill or workflow, so those read `invocable_by: unknown` and carry no recommended integration.
- A dismissal in the overlap store can carry `native_rebaselined`, the date its native fingerprint was recomputed from docs text without a new ruling. This repository's store marks 96 of its 143 dismissals this way. A store of your own that holds dismissals fingerprinted from the binary lists those pairs once as resurfaced; `overlap.py dismiss` refreshes them.

### Removed

- **Breaking:** the `/harness-ops:inventory` readers of the Claude Code binary, with `--binary`, `--binary-only`, `--reader`, `--self-check` and the acorn and eslint-scope install. They cannot read Claude Code 2.1.339 or later, which embeds no JavaScript source.
- **Breaking:** the `--builtin-json` option of `/harness-ops:audit-mod-posture` and the `--cli-version` option of `overlap.py`.
- The native-surface drift pass of `/harness-ops:changelog apply` (Phase 5), which needed those readers. Phase 5 still checks effort pins and lists the behavior probes a release touches.
