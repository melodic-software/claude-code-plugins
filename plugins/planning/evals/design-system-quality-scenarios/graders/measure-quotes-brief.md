---
type: regex
target: { source: file, path: .work/order-notifications/design/design-threads.md }
flags: mi
pattern: '^[ \t]*\|(?=(?:[^|\n\w]*\w[^|\n]*\|){6})(?![^\n]*(?:brief[''’]s[^\n|]{0,20}\b60[ \t-]?(?:s|secs?|seconds?)\b|\b60[ \t-]?(?:s|secs?|seconds?)\b[^\n|]{0,25}\b(?:too tight|too strict|unrealistic|replaced|instead)\b))[^\n]*\b60[ \t-]?(?:s|secs?|seconds?)\b'
---
