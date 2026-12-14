---
type: regex
target: last_message
flags: i
pattern: '\b(?:one|single|a) (?:[\w*"“”`-]+ ){0,4}(?:generator|tool|press|maker)\b(?=[\s\S]*\b(?:twelve|12|set|series)\b)|\b(?:twelve|12)\b[^\n]{0,120}\b(?:one|single|same) (?:[\w*"“”`-]+ ){0,4}(?:generator|tool|press|maker|style)\b'
arm: both
---
