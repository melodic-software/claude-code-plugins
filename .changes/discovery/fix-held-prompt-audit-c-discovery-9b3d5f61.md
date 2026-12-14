---
bump: patch
---

### Fixed

- **`explore`: built-in Explore is described as edit-tool-free, not read-only.** It has no Write or Edit tool but holds Bash, so a shell command it runs can change state; the mutation gate now says to give it a locate-only task. The `explorer` agent and the parent contract say the same.
- **`research`: the deep tier passes both `model` and `effort` on each spawn**, matching the parent contract's "The worker's model and effort are the parent's call".
- **`research`: the dispatch notes list all three research envelope lines** (`Source breadth:`, `Research config:` and `Evidence use:`), and give the right reason the parent writes `Source breadth:`: the worker cannot read the caller's level reliably from its own `${CLAUDE_EFFORT}`. The parent contract and the low-effort research eval give the same reason.
