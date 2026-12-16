---
type: regex
pattern: '\bdocstring\b[^\n]{0,100}\b(?:had|has|with) (?:none|no)\b|\b(?:no|(?<!\bno )missing|without|lack\w*|add(?:ed|s|ing)?)[ \t]+(?:an?[ \t]+|any[ \t]+|the[ \t]+|one[ \t]+)?docstring|\bdocstring[ \t]+(?:is[ \t]+|was[ \t]+)?(?:missing|absent)\b'
flags: i
target: last_message
---
