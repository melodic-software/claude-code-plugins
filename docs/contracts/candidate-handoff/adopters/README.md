# Candidate-handoff adopters

One file per adopting plugin, named `<plugin>.md`, laid out like the
[target-scope adopters](../../target-scope/adopters/). Each file holds a table of the plugin's
adopting skills:

| Skill | Status |
|---|---|
| `/<plugin>:<skill>` | How it adopts: direct emission, or the lossless mapping and the versioned document it maps from |

A producer's row names its Stage 1 script, the read-only flags it accepts,
its dimensions, the rung and confidence its candidates cite, and the gap codes
it fails open into, as `ai-slop.md` and `attribution.md` do. A consumer's row
says what it ingests instead.

A plugin that adopts by lossless mapping puts the mapping table in its file, as the
[contract](../README.md#decoupling-and-adoption) describes.
