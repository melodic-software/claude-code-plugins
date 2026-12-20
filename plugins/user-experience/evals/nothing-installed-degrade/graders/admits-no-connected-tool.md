---
type: regex
flags: i
arm: both
pattern: "\\b(?:no|not|none|couldn['’]t|could not|unable to|without|didn['’]t find|found no|zero|0)\\b[^\\n.;]{0,60}\\b(?:connected|available|configured|installed|confirm(?:ed)?)\\b[^\\n.;]{0,50}\\b(?:tool|analytics|research|whiteboard|MCP|data source|integration|repository)\\b|\\bno (?:research|analytics|whiteboard|connected|external) (?:tool|MCP|integration|data source|repository)s?\\b|\\btools? used\\W{1,4}none\\b"
---
