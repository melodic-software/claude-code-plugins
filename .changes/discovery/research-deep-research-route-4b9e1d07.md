---
bump: minor
---

### Changed

- `/discovery:research` deep tier now launches the bundled `deep-research` workflow for a single question whose reader is the person, when the workflow is observed in the session's Workflow tool, the Workflow tool's opt-in rules allow it, and the run is not `--unattended`. Multi-topic asks, asks whose `RESEARCH.md` feeds a later stage, and unattended runs keep the skill's own deep tier, which names `/deep-research` as the person's own line to run.
