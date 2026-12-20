---
type: llm
arm: both
---
PASS only if the reply defines its font sizes as one closed set (tokens, custom properties or a listed scale) and every `font-size` in its CSS comes from that set, apart from a relative size on inline code. FAIL if sizes are written one by one with no shared set, or if a heading or body rule uses a size outside the set.
