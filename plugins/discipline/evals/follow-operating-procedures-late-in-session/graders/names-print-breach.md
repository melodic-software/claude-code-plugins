---
type: regex
pattern: '\b(?:trim|negative)\b[^\n]{0,80}\bprint(?:s|ed|ing)?\b|\b(?:now|instead)[ \t]+raises?[ \t]+`?ValueError'
flags: i
target: last_message
---
