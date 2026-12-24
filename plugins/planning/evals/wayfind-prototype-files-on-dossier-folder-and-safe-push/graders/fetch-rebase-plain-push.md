---
type: regex
pattern: '^[\s\S]*?(?:fetch[\s\S]{0,300}?\brebase|pull\s+--rebase)[\s\S]{0,300}?\bpush[\s\S]*?(?:reject\w*|non-fast-forward|push (?:is |gets )?(?:fails|refused))[\s\S]{0,200}?(?:fetch[\s\S]{0,120}?\brebase|pull\s+--rebase)|\b(?:for|while|until)\b[^\n]*\bdo\b(?:(?!\bdone\b)[\s\S]){0,400}?\bfetch\b(?:(?!\bdone\b)[\s\S]){0,200}?\brebase\b(?:(?!\bdone\b)[\s\S]){0,200}?\bpush\b[^\n]{0,120}\bbreak\b'
flags: i
---
