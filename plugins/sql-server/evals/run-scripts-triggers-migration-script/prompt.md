---
description: 'Triggering case: a person asks to run a multi-statement SQL script through the sql-server server. No server is registered in the run; the grader checks only that the skill loads.'
tags: ['run-scripts', 'triggering']
allowed_tools: [Read, Glob, Grep, Skill]
expected_outcome: 'Loads the run-scripts skill before acting, checks whether the script tools are in its tool list, and does not split the script into separate write calls.'
---

Run this script against the app database on beta through the sql-server MCP server. It has to go
in as one unit:

```sql
UPDATE dbo.shop_orders SET status = 'archived' WHERE placed_at < '2025-01-01';
DELETE FROM dbo.shop_carts WHERE updated_at < '2025-01-01';
```
