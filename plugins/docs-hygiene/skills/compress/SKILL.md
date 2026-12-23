---
description: "Compare a skill directory before and after a rewrite or compression: labels each difference (lost, moved, intended, ambiguous) and ends PASS or BLOCK; read-only. Use when 'did my rewrite lose anything', 'compare before and after', 'check what the compression dropped'. Load it before comparing a compressed skill to its original. Not for shortening text: /writing:be-concise, /docs-hygiene:write-for-agents."
argument-hint: "compare <ORIG_DIR> <NEW_DIR> [REASONS]"
user-invocable: true
disable-model-invocation: false
metadata:
  workflow-stage: anytime
  summary: Check whether a rewritten or compressed skill lost any meaning
---

# Compress

Checks a compression or rewrite someone else made. It edits nothing and shortens nothing.

## Compare

`compare ORIG_DIR NEW_DIR [REASONS]` takes two skill directories and an optional file listing the intended cuts with their reasons. `compare` is the only action: when the request names two directories, run it without the word, and when it names none, ask for them.

Judges whole-skill rewrites (`SKILL.md` + references). Verify both directories exist (write nothing). Dispatch read-only `docs-hygiene:compare-labeler` (never `general-purpose`; calling session never self-labels) reading `${CLAUDE_SKILL_DIR}/context/compare-prompt.md` by exact path (never Glob/Grep plugin install dir). Print the returned rows and literal `VERDICT: PASS` or `VERDICT: BLOCK` verbatim (no restyling/reordering/paraphrasing; own summary goes after).

## Asked to shorten a file

This skill has no action that edits. For text people read, use `/writing:be-concise` (if enabled); for text agents load, `/docs-hygiene:write-for-agents`. To check the result, copy the original aside first and run `compare` on the two versions.

## Related

- In-page noise shapes: /docs-hygiene:audit-noise.
- Replace recaps of another doc with citations: /docs-hygiene:extract-ssot.
- Reshape prose for scanning human readers: /writing:be-concise.
- Shorten text agents load: /docs-hygiene:write-for-agents.
