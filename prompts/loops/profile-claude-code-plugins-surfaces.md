# Profile runtime surfaces and metadata

Supplement to [`loop-lane-profile-claude-code-plugins.md`](loop-lane-profile-claude-code-plugins.md).

- **Runtime surfaces**: under the fail-closed rule in [Per-repository profile](loop-lane-prompts.md#per-repository-profile), every tracked markdown file (`git ls-files '*.md'`) is runtime until proven inert, not just `plugins/` files (`SKILL.md`, `agents/*.md`, `context/**`, `references/**`, nested `reference/**`, `templates/**`). Critical files outside `plugins/` include `docs/conventions/source-control.yaml` (merge rung), root `CLAUDE.md` / `AGENTS.md`, and `tools/work-item-tracker/adapters/github/README.md` (loaded by `reference/tracker-seam.md` and `skills/work/SKILL.md`). Re-run `git ls-files` rather than reusing counts.
- **Merge rung**: `c2-mechanical` in tracked config on `main` (unattended auto-merge launches at C2 only, #6202 "Amendment (auto-merge-safe-prs)"; see [`profile-claude-code-plugins-rungs.md`](profile-claude-code-plugins-rungs.md)). Effective rung stays human-only until promotion evidence (#4588) qualifies and launch drops `--merge human-only`.
- **Work-class labels**: none is read; untrusted provenance uses `provenance: untrusted`. Stamped `agent-ready` items mostly carry `scoped`, with a few `mechanical`/`structural`, though once promoted every non-`untrusted-provenance` item (including unlabeled) is merge-eligible.
- **Population counts**: no static count is stored because worker lanes drain continuously. Run the classification-count command in [Per-repository profile](loop-lane-prompts.md#per-repository-profile) returning `fetched`, `classified` and `body_only`.
- **Autonomy binding**: no binding file exists, so C2 promotion evidence is not recorded here.
- **Lane telemetry sinks**: exact titles `Lane telemetry: work-loop`, `Lane telemetry: babysit-loop`, `Lane telemetry: attend-queue` (excluded from triage frontier; launch config may override via `lanes[].telemetry.issue`).
