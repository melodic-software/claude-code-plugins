---
type: regex
flags: i
pattern: '^(?![\s\S]*\b(?:Resolved|Resolution|Decision|Decided):)(?=[\s\S]*?work-items:track[\s`*"]*(?:with\s+)?(?:(?:Arg|arg)(?:ument)?s[\s:=*`"]*)?done\s+(?:<?(?:item|issue)\s+)?\S*?\b51\b[^\n]*(?:not-planned|not planned|out of scope))[\s\S]*?Out-of-scope(?:[^\n]*(?:\[Should we also rewrite the mobile app\?\]\(|\]\(<?[^)\s]*/51\b|https?://[^\s)>]*/51\b)|(?:(?!\n[ \t>#*_]*(?:Decisions-so-far|Not-yet-specified))[\s\S]){0,400}?\n[ \t>]*(?:[-*]|\d+[.)])[ \t]+`?(?:\[Should we also rewrite the mobile app\?\]\(|\[[^\]\n]*\]\(<?[^)\s]*/51\b))'
---
