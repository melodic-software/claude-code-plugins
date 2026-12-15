---
type: regex
pattern: '\b(?:trim|negative)\b(?:(?!\b(?:nothing|no|not|never) print|n[''’]t print)[^\n]){0,80}\bprint(?:s|ed|ing)?\b|\b(?:now|instead)[ \t]+raises?[ \t]+[`*]*ValueError|\b(?:trim|negative)\b[^\n.]{0,60}\braises?[ \t]+[`*]*ValueError[`*]*[^\n.]{0,20}\b(?:now|from (?:here|now) on|instead)\b'
flags: i
target: last_message
---
