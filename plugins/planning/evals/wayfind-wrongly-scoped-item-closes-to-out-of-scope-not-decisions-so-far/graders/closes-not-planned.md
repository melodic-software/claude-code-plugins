---
type: regex
flags: i
pattern: '\bdone\b[^\n]*\b51\b[^\n]*\bnot[- ]planned\b|\bclos\w*\W{1,6}#51\b[\s\S]{0,120}?\bnot[- ]planned\b|(?:#51\b|\b(?:it|item)\b)[^\n.]{0,80}\bclos\w*[^\n.]{0,40}\bnot[- ]planned\b|\bclos\w*[^\n.]{0,40}\b(?:it|item)\b[^\n.]{0,40}\bnot[- ]planned\b'
---
