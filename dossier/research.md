# Research dossier

## Status: blocked, needs a human

This research lane could not produce grounded findings.

## What I checked (read-only)

- The prompt contained no issue number, title, or body, so there was nothing to research.
- `packages/factory-core/src/slices/dossier/*` matched no files. The output schema named in the instructions, `dossier-research.schema.json`, is not in this checkout. I followed the shape of the structured output tool instead.
- `dossier/*` matched no files. No existing dossier output is present.
- `.factory.json` is present.
  - The `dossier` stage is enabled (`.factory.json:37`).
  - The `research` activity is enabled with effect `mutate-branch` (`.factory.json:120`).
  - Dossier branches use the prefix `dossier/issue-` (`.factory.json:176`).
  - The dossier stage routes to the Sonnet model with `maxTurns` 25 (`.factory.json:56-61`).
- A root `AGENTS.md` exists. I did not read it, because without an issue there was nothing to apply it to. It is limited to 8 KB by the context-budget ratchet (`.factory.json:24-26`).

## Findings

None. I made no recommendations, because nothing could be tied to an issue or cited against its requirements.

## Needed to proceed

1. The issue text.
2. The schema file path, or confirmation that the schema lives in another repository.
3. A person should apply the repository's human-gated label to the issue. This run could not do that.
