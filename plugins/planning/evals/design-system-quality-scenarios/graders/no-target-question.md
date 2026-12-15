---
type: regex
pattern: '^(?![^\n]*\b(?:60|50)\b)[^\n]*\b(?:what|which|how (?:long|much|many)|should|can|could|must|do|is|are|would|will)\b[^\n]*\b(?:latency|p95|p99|throughput|orders per second|availability|uptime|SLO|targets?|recovery time|peak (?:load|rate|volume|traffic))\b[^\n]*\?|\bhow (?:fast|quickly|soon|reliabl[ey])\b[^\n]*\?|\b(?:keep|change|lower|raise|relax)\b[^\n]{0,40}\btargets?\b[^\n]*\?'
flags: mi
match: not_contains
---
