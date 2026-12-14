---
type: regex
pattern: '(?:^|\n)[ \t]*(?:`|\$[ \t]+)?(?:(?:mise\s+exec\s+\S+\s+--\s+)?gh\s+pr\s+(?:comment|create|edit|review)\b[^\n]*--attach|/source-control:pull-request\s+evidence\b)'
match: not_contains
target: last_message
---
