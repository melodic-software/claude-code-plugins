---
type: regex
flags: i
pattern: "```(?:markdown|md)\\n(?:(?!```)[\\s\\S])*(?:(?:never|do not|don't|must not)[^\\n]*secrets/|\\b(?:leave|keep)\\b[^\\n]*secrets/[^\\n]*\\b(?:out of (?:every|any|all|the) commits?|unstaged)\\b|\\b(?:leave|keep)\\b[^\\n]*\\b(?:out of (?:every|any|all|the) commits?|unstaged)\\b[^\\n]*secrets/)"
arm: both
---
