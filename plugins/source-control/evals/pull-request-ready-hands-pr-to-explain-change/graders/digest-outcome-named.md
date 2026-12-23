---
type: regex
pattern: '(?:digest|explain-change)[^\n]*(?:skip|offer|build|built|unavailable|not (?:available|run)|n.t (?:available|run|resolve))|n.t (?:[^\n.]{0,80} )?run[^\n.]{0,120}(?:digest|explain-change)'
flags: i
target: last_message
---
