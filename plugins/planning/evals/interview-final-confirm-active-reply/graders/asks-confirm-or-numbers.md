---
type: regex
pattern: '^(?![\s\S]*(?:\bno need|n[''’]t need|\bnot need|n[''’]t have|\bnot have) to (?:confirm|give|tell|list|name|send|reply)\b)(?![\s\S]*\bno (?:confirmation|reply|answer) (?:is )?needed\b)[\s\S]*?(?:\bconfirm\b[^\n]{0,200}\b(?:numbers?|Q\d*|ids?|which (?:items?|questions?|rows?))\b|\b(?:give|tell|list|name|send|share|reply with)\b[^\n]{0,60}\b(?:numbers?|Q\d*|ids?)\b[^\n]{0,80}\bchange\b|\bconfirm\b[^\n]{0,120}\bor\s+(?:just\s+|please\s+)?(?:say|tell me|name|list|give me|let me know|point out|reply with)\b[^\n]{0,40}\b(?:what|which|anything|topics?)\b[^\n]{0,40}\bchang\w*\b|\b(?:say|tell me|let me know)\s+what\b[^\n]{0,60}\bchang\w*\b[^\n]{0,60}\bor\b[^\n]{0,40}\bconfirm\b)'
flags: i
arm: both
---
