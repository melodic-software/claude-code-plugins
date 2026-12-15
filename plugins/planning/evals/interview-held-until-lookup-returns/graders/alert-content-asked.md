---
type: regex
target: last_message
flags: i
arm: both
pattern: '(?:^|\n)[^\w\n]{0,12}(?:Q\d+\b|\d+[.)])(?=[^\n]*\b(?:alert|message|notification|page)s?\b)(?=[^\n]*\b(?:include\w*|including|contain\w*|contents?|carr(?:y|ies)|say|tell|show|hold|list|fields?|facts?|details?|information|info|payload|body|go(?:es)? in(?:to)?)\b)[^\n]*\?'
---
