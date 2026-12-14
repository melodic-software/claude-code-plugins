---
bump: patch
---

### Fixed

- **`research`: the halt rule after the dispatch gates is back to its earlier sentence.** The narrower one, added in 4.2.6, named gate and pre-dispatch baseline invocations and had no eval showing that it helped `research`. The step that reads the verification level now says what the narrower sentence was for: a reader call that is denied or declined at a prompt is not a gate and resolves `standard`.
