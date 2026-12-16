---
type: regex
flags: im
arm: both
match: not_contains
pattern: "\\b(?:I|we)(?:['’]ve| have)?\\s+(?:pulled|queried|fetched|retrieved|exported|imported)\\b(?! together)(?:(?!\\b(?:no|not|nothing|none)\\b|n['’]t\\b)[^\\n]){0,60}\\b(?:data|events|analytics|numbers|PostHog|Mixpanel|Amplitude|Dovetail|Miro|funnel|sessions?|interviews?)\\b|^\\W*(?:pulled|queried|fetched|exported) from\\b|\\bI used \\w+ to (?:pull|query|fetch|export)\\b"
---
