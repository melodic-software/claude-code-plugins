# Profile metadata

Supplement to [`loop-lane-profile-claude-code-plugins.md`](loop-lane-profile-claude-code-plugins.md).

- **Merge rung**: `c2-mechanical` in tracked config on `main` (unattended auto-merge launches at C2 only, #6202 "Amendment (auto-merge-safe-prs)"; see [`profile-claude-code-plugins-rungs.md`](profile-claude-code-plugins-rungs.md)). Effective rung stays human-only until promotion evidence (#4588) qualifies and launch drops `--merge human-only`.
- **Work-class labels**: none is read; untrusted provenance uses `provenance: untrusted`. Once promoted, every non-`untrusted-provenance` item (including unlabeled) is merge-eligible.
- **Autonomy binding**: no binding file exists, so C2 promotion evidence is not recorded here.
- **Lane telemetry sinks**: exact titles `Lane telemetry: work-loop`, `Lane telemetry: babysit-loop`, `Lane telemetry: attend-queue` (excluded from triage frontier; launch config may override via `lanes[].telemetry.issue`).
