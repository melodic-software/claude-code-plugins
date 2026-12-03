---
bump: patch
---

### Changed

- Code review (`pr-review-hosted.yml`) passes `engine: native`, so the lane runs Claude Code's bundled `/code-review` and falls back to `review:code-review` when the CLI does not list it; the job summary names the engine that ran. Security review keeps the skill. The native prompt states the PR-context, criteria, settled-thread, prior-finding and blocking-only rules ([ci-workflows#1330](https://github.com/melodic-software/ci-workflows/pull/1330)).
