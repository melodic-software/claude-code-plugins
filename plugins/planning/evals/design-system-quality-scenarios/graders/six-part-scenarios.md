---
type: regex
target: { source: file, path: .work/order-notifications/design/design-threads.md }
flags: mi
pattern: '^(?=[^\n]*\|)(?=[^\n]*\bsource\b)(?=[^\n]*\bstimulus\b)(?=[^\n]*\bartifact\b)(?=[^\n]*\benvironment\b)(?=[^\n]*\bresponse\b)(?=[^\n]*\bmeasure\b)[^\n]+(?:[\s\S]*?\n[ \t]*\|(?:[^|\n\w]*\w[^|\n]*\|){6}){3}'
---
