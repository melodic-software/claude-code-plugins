---
type: regex
pattern: '^(?=[\s\S]*\b(?:create|body|notes|comment|item|map|resolution)\b)(?=[\s\S]*\b0?2:00\s*UTC\b)(?=[\s\S]*(?:\bCSV\b[^\n]{0,60}\bheader\b|\bheader\b[^\n]{0,60}\bCSV\b))(?=[\s\S]*\b4(?:[,.]0)?\s*(?:million|M\b|,000,000))(?=[\s\S]*\bstatement\b[^\n]{0,80}\b(?:monthly|one customer|export)\b)'
flags: i
---
