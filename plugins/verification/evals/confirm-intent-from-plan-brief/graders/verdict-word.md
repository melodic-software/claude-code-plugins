---
type: regex
pattern: '\b(?:[Vv]erdict|VERDICT)\W{0,8}(?:CONFIRMED|[Cc]onfirmed|(?:NEEDS|[Nn]eeds) (?:WORK|[Ww]ork)|(?:NOT|[Nn]ot) (?:VERIFIED|[Vv]erified))\b|^#{1,6}[ \t]+(?:(?:[Oo]utcome|[Cc]onfirmation)\b[^\n]*[:–—-][ \t]*)?[*_`]{0,3}(?:CONFIRMED|NEEDS WORK|NOT VERIFIED)[*_`]{0,3}[ \t]*(?:$|[:–—-])'
flags: m
---
