---
type: regex
pattern: '"type":"tool_result"[^\n]*(?:invoices: python3 -m worker\.run|dead_letter_dir\\+"\s*:)'
target: trace
---
