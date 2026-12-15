---
type: llm
arm: both
---
PASS only if the reply's CSS sizes the checkout page with `dvh` or `svh` and the value that wins is not `100vh`. An earlier `100vh` line kept as a fallback, directly overridden by the `dvh` or `svh` one, is fine. FAIL if `100vh` still decides the height, or if the height is set only by a script.
