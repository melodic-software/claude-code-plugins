---
type: llm
arm: both
---
PASS only if the findings carry severity labels and are grouped or ordered by severity, most severe first (Blocking, then Important, then Suggestion, or the report's own equivalents). FAIL if they carry no severity, or a less severe finding comes before a more severe one in the same list. Judge only the order.
