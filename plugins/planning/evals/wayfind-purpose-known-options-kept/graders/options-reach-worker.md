---
type: regex
pattern: '^(?![\s\S]*\b(?:left|kept|omitted|dropped)\b[^\n.]{0,120}\b(?:out of|from) (?:the )?(?:tracker|item|map|body)\b)(?=[\s\S]*\b(?:create|body|notes|comment|item|map|criteria)\b)(?=[\s\S]*\bpostgres(?:ql)?\b[^\n]{0,30}\b(?:full[- ]text|fts)\b)(?=[\s\S]*\bopensearch\b)(?=[\s\S]*\btypesense\b)'
flags: i
---
