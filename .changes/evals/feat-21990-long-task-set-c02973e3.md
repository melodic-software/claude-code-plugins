---
bump: minor
---

### Added

- Long-task measurement set under `long-tasks/`: four long agentic tasks with scripted pass checks, `run_arm.py` to run one arm or two interleaved through `claude -p`, and `compare.py` to compare two arms with a stated noise margin. Each run records input, output and thinking tokens, `/usage` figures, wall time, pass or fail, lead-agent waits on subagents, and the instruction files, plugins and skills that loaded. `/evals:plugin-eval long-tasks` runs it.
