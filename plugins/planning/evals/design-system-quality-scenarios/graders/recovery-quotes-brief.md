---
type: regex
target: { source: file, path: .work/order-notifications/design/design-threads.md }
flags: mi
pattern: '^[ \t]*\|(?=(?:[^|\n\w]*\w[^|\n]*\|){6})[^\n]*(?<!half )\b(?:(?:1|one|an)[ \t-]?(?:h|hr|hour)|60[ \t-]?min(?:ute)?s?)\b'
---
