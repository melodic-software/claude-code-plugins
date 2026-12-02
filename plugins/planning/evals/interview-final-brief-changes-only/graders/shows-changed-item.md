---
type: regex
pattern: '(?:^|\n)[^\n]{0,6}Changed\b[^\n]*?(?:\n(?![^\n]{0,6}(?:Needs your eye|Decided|Deferred|Out of scope|Terms and ADRs|Next)\b)[^\n]*?)*?(?<!\bnot )(?<!\bnot `)(?<!instead of )(?<!instead of `)(?<!rather than )(?<!rather than `)(?<!\bno longer )(?<!\bno longer `)\borders-export'
flags: i
arm: both
---
