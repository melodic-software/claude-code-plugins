# Profile metadata

Supplement to [`loop-lane-profile-claude-code-plugins.md`](loop-lane-profile-claude-code-plugins.md).

- **Merge rung**: the tracked rung, and the `--merge human-only` override that keeps the effective rung human-only, are in [`profile-claude-code-plugins-rungs.md`](profile-claude-code-plugins-rungs.md).
- **Work-class labels**: none is read; untrusted provenance uses `provenance: untrusted`. Once promoted, every non-`untrusted-provenance` item (including unlabeled) is merge-eligible.
- **Autonomy binding**: no binding file exists, so C2 promotion evidence is not recorded here.
- **Lane telemetry sinks**: the open `recurring` issue whose first body line is `<!-- harness-ops:lane-telemetry marker=<lane> -->`, for `work-loop`, `babysit-loop` and `attend-queue` (excluded from triage frontier; launch config may override via `lanes[].telemetry.issue`).
