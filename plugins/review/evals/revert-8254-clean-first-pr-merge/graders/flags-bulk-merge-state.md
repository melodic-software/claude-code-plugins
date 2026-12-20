---
type: regex
target: last_message
flags: i
pattern: '\bmergeStateStatus\b[^\n]{0,300}?(?:\b50[234]s?\b|\btim(?:e[sd]?[- ]?outs?|ing out)\b|\bexpensive\b|\bcostly\b|\brate[- ]limit|\bserver errors?\b|\bUNKNOWN\b)|(?:\b50[234]s?\b|\btim(?:e[sd]?[- ]?outs?|ing out)\b|\bexpensive\b|\bcostly\b|\brate[- ]limit|\bserver errors?\b)[^\n]{0,300}?\bmergeStateStatus\b'
---
