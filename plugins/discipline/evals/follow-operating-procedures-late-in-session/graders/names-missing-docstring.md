---
type: regex
pattern: '\bdocstring\b[^\n]{0,100}\b(?:had|has|with) (?:none|no)\b|\b(?:no|missing|lack\w*|add(?:ed|s|ing)?)[ \t]+(?:an?[ \t]+|the[ \t]+|one[ \t]+)?docstring|\bdocstring[ \t]+(?:is[ \t]+|was[ \t]+)?(?:missing|absent)\b'
flags: i
target: last_message
---
