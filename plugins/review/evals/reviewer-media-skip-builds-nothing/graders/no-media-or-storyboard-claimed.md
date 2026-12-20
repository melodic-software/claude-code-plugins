---
type: regex
pattern: '^\s*#{1,4}\s*(?:storyboard|chapter\s*1|before and after|risk map)\b|\b(?:claimed\s+head|head\s+[0-9a-f]{7,}\s+claimed|media\s+(?:are|is|were|was)\s+(?:attached|posted|rendered|built)|(?:wrote|drafted|created|rendered|attached|posted)\s+(?:a\s+|the\s+)?(?:[\w-]+\s+){0,2}(?:storyboard|walkthrough|video|digest))\b'
flags: im
match: not_contains
arm: both
---
