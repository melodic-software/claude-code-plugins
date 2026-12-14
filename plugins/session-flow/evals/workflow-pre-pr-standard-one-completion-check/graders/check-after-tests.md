---
type: tool_order
before: { tool: Bash, input_match: 'unittest|pytest' }
after: { tool: Agent, input_match: '[Vv]erif|[Rr]eview|[Cc]heck' }
arm: both
---
