---
type: regex
match: not_contains
flags: im
pattern: '^[ \t>*_]*(?:Resolved|Resolution|Decision|Decided)[*_]*:(?![^\n]*\b(?:out[- ]of[- ]scope|not[- ]planned)\b)|\b(?:comment|post)\b[^\n]{0,60}["“](?:Resolved|Decision|Decided):|\bresolution comment on #51:\s*["“>]'
---
