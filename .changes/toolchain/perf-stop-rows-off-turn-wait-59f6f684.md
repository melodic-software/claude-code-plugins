---
bump: patch
---

### Changed

- The result gate is two Stop rows, one per `turn_end_result_gate` mode. `enforce` still runs before the turn ends and blocks once on a recorded `FAIL`. `advisory`, the default, now runs in the background (`async: true`): the turn end does not wait for its git work, and its warning reaches Claude on the next turn instead of showing to you. Under `advisory` or `off` the turn-end wait pays only the `enforce` row's `node` start, which reads the option and exits ([#20550](https://github.com/melodic-software/claude-code-plugins/issues/20550)).
- Under `advisory`, the turn-end warning for a tree with no recorded result states the fact and no longer tells Claude to run `/toolchain:check`; under `enforce`, where you see it, it still names that next step. The synchronous row's status line reads "Running the turn-end result gate...", true in every mode.

### Fixed

- A recorded `FAIL` that `advisory` already reported in a session now still blocks once after the mode is switched to `enforce`: the per-session dedupe key includes the mode.
