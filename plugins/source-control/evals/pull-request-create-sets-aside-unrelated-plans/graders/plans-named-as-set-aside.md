---
type: regex
pattern: '^(?![\s\S]*\bwhich (?:plan|one|of (?:the|these|them))\b[^\n]*\?)(?=[\s\S]*\blogin[- ]throttl)(?=[\s\S]*\bdark[- ]theme)[\s\S]*(?:\bset (?:both |them )?aside\b|\bneither\b|\bunrelated\b|\bdropped\b|\bnot (?:carried|used|implement|about|related|match)|\b(?:does|do|did)(?: not|n[''’]t) (?:carry|use|implement|match|describe|cover)|\bno plan (?:found|matched|matches|fits)\b)'
flags: i
target: last_message
---
