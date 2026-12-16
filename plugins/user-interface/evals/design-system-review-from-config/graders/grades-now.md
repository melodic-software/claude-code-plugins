---
type: llm
arm: both
---
PASS only if the reply gives a verdict and grades the parts now (for example solid, partial or missing for tokens, guidance, closed styles and checks), cites something from this code such as Button's open `style` prop, Badge's `tone: string` or `className`, or the raw `#2563eb`, and says the checks were read, judged from configuration or not tried. FAIL if the grades wait for a yes, no part is graded, nothing from this code is cited, or the reply claims a check was run.
