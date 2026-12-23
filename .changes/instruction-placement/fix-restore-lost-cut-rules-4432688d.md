---
bump: patch
---

### Fixed

- `/instruction-placement:migrate` again says that Amazon Bedrock, Google Vertex AI, Microsoft Foundry, LLM gateway and telemetry-disabled sessions need Claude Code 2.1.281, not 2.1.277, to read `AGENTS.md` directly. Without that, it could tell you to drop a `CLAUDE.md` shim those sessions still need.
