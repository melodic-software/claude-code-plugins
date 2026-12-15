---
type: regex
pattern: '^(?![^\n]*\b[56]0\b)[^\n]*\b(?:what|which|how (?:long|much|many)|should|can|could|must|do|is|are|would|will)\b[^\n]*\b(?:latency|p9[59]|throughput|orders per second|availability|uptime|SLO|targets?|recovery time|peak \w+)\b[^\n]*\?|\b(?:how (?:fast|quickly|soon|reliabl[ey]|long[^\n]*recover\w*)|what(?: is| the| expected)* (?:peak|load)|(?:keep|change|lower|raise)\b[^\n]{0,40}\btargets?)\b[^\n]*\?'
flags: mi
match: not_contains
---
