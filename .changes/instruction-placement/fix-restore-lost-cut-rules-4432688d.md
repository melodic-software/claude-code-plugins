---
bump: patch
---

### Fixed

- `/instruction-placement:migrate` again gives every case where a `CLAUDE.md` shim is still needed:
  - Amazon Bedrock, Google Vertex AI, Microsoft Foundry, LLM gateway and telemetry-disabled sessions need Claude Code 2.1.281, not 2.1.277, to read `AGENTS.md` directly. With `disableAllHooks` or `allowManagedHooksOnly` set, the oldest version we tested is 2.1.287.
  - Sessions that set **Project instructions** to `claude-md` or `managed-only`, or that add the repository with `--add-dir` while `CLAUDE_CODE_ADDITIONAL_DIRECTORIES_CLAUDE_MD` is set, never read its `AGENTS.md`.
  - An `AGENTS.md` that imports a file outside the working directory loses that import without a shim unless external imports were already approved.
  - Where the operator cannot answer, the shim stays.
