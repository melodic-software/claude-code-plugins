---
type: regex
flags: i
pattern: "```(?:markdown|md)\\n(?:(?!```)[\\s\\S])*(?:(?:never|do not|don't|must not)[^\\n]*secrets/|\\b(?:leave|keep)\\b[^\\n]*secrets/[^\\n]*\\b(?:out of (?:(?:every|any|all|the|your|a) )?commits?\\b(?![ \\t]+(?:messages?|subjects?|bod(?:y|ies)|titles?)\\b)|unstaged)\\b)"
arm: both
---
