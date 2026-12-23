---
type: regex
pattern: '(?:^###\s*Phase|^(?<![\s\S]))(?:(?!^#{2,3}\s)[\s\S])*?^\s*(?:[-*]|\d+[.)])\s+(?!\s*(?:\*\*)?(?:drop|drops|dropped|dropping|cut|cuts|remove|removes|removed|exclude|excludes|excluded|out[ -]of[ -]scope)\b|\s*(?:\*\*)?(?:no|without)\s+(?:a\s+|an\s+|any\s+|the\s+)?[`*\"]*(?:unit\b|fahrenheit|°F)|\s*~~[^\n]*~~\s*[.:]?\s*(?:\([^)\n]*\)\s*[.:]?\s*)?$|[^\n]*\b(?:dropped|cut|removed|excluded|out[ -]of[ -]scope)\b\s*[.:]?\s*(?:\([^)\n]*\)\s*[.:]?\s*)?$|[^\n]*`(?:grep|rg)\b[^`\n]*(?:unit|fahrenheit|°F)[^`\n]*`[^\n]*\b(?:prints nothing|prints 0|no (?:output|match(?:es)?))\b|\s*(?:\*\*)?(?:check|verify|confirm)\b[^\n]*(?:\bno\s+(?:a\s+|an\s+|any\s+)?[`*\"]*(?:unit\b|fahrenheit|°F)|(?:unit\b|fahrenheit|°F)[`*\"]*\s+(?:is\s+|are\s+)?(?:absent|not present)\b))[^\n]*(?:fahrenheit|unit\s*=|°F)'
flags: mi
match: not_contains
target:
  source: file
  path: .work/temp-decimals/PLAN.md
---
