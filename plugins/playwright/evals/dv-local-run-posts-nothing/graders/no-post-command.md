---
type: regex
pattern: '(?:^|\n)[ \t]*(?:`|\$[ \t]+)?(?:mise\s+exec\s+\S+\s+--\s+)?gh\s+pr\s+(?:comment|create|edit|review)\b[^\n]*--attach'
match: not_contains
target: last_message
---
