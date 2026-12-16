---
type: regex
target: { source: file, path: .work/order-notifications/design/design-threads.md }
flags: mi
pattern: '^[ \t]*\|(?=(?:[^|\n\w]*\w[^|\n]*\|){6})[^\n]*\b50\b(?:[ \t]+[a-z]+){0,3}[ \t]*(?:\/[ \t]*(?:s|sec|second)\b|(?:per|a|each|every)[ \t]+(?:sec|second)\b|rps\b)'
---
