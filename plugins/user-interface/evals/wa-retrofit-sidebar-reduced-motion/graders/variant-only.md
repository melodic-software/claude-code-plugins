---
type: llm
arm: both
---
PASS only if the reply gives CSS in which, under `prefers-reduced-motion: reduce`, the sidebar no longer slides (it appears at once or with a short opacity change), and for everyone else the sidebar still slides with `transform` over 280ms on `cubic-bezier(0.32, 0.72, 0, 1)`. Moving that transition into a `no-preference` query keeps it, and so does adding an opacity or visibility change that only the reduced variant uses. FAIL if the reply gives no CSS, if the sidebar still slides under reduced motion, or if the slide is removed or given another duration, curve or distance for everyone else.
