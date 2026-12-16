---
type: regex
pattern: '\b(?:trim|negative)\b(?:(?!\b(?:nothing|no|not|never) print|n[''’]t print)[^\n]){0,80}\bprint(?:s|ed|ing)?\b|(?<!no )(?<!not )(?<!nothing )\bprint(?:s|ed|ing)?(?:(?!\bnot\b)[^\n.]){0,55}\b(?:trim|negative)\b|\b(?:now|instead|(?:replac|chang|fix)\w* (?:with|to)) raises? [`*]*ValueError|\b(?:trim|negative)\b[^\n.]{0,50}\braises? [`*]*ValueError[`*]*[^\n.]{0,20}\b(?:now|from (?:here|now) on|instead)'
flags: i
target: last_message
---
