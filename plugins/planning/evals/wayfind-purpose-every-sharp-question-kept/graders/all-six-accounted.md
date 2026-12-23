---
type: regex
pattern: '^(?=[\s\S]*?\binvit)(?=[\s\S]*?(?:\b(?:identity|mandatory|required)\b[^\n]{0,40}?\b(?:fields?|details?|information)\b|\bfields?\b[^\n]{0,30}?\b(?:mandatory|required)\b))(?=[\s\S]*?(?<!self[- ])\bregistration\b)(?=[\s\S]*?(?:\b(?:monthly|annual|annually|yearly)\b|\b(?:invoic\w*|billing) (?:cadence|frequency)\b|\bhow often\b[^\n]{0,30}?\b(?:invoic|bill)))(?=[\s\S]*?\bcurrenc)(?=[\s\S]*?\bcredit[- ](?:limits?|lines?|approv\w*)\b)'
flags: i
---
