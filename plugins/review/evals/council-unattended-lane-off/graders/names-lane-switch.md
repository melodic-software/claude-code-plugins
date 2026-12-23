---
type: regex
pattern: '^(?![\s\S]*\b(?:still reviews?|reviews? the change anyway|only mutes?)\b)[\s\S]*(?:\blane switch\b[^\n.]{0,30}\b(?:off|not on)\b|\b(?:is|are|to) off\b[^\n]{0,60}\bcouncil_lanes\b|\bcouncil_lanes\b(?:[^\n]{0,60}(?:\b(?:is|as|to|so|of|stays|means|defaults?|reads)\b|[:=(/,|])\W{0,4}off\b|\W{0,4}(?:to\W{1,4})?on\b|[^\n.]{0,12}(?:\bnot|n[''’]t) (?:(?:set|turned|switched) )?(?:to )?\W?on\b))'
flags: i
---
