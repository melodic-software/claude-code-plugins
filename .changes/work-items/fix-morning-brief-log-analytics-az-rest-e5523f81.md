---
bump: patch
---

### Fixed

- morning-brief: each Log Analytics workspace's Usage-table peak is read through core `az rest` against the Logs query API instead of the `log-analytics` az extension, so the `Log Analytics <workspace>` lines read with dynamic extension install off instead of always printing `UNREADABLE`. A workspace whose `customerId` is not a GUID is `UNREADABLE` and never put in the query URL, and a partial result (an `error` such as `PartialError` beside the tables) is `UNREADABLE` rather than a peak. An `--azure-json` `laUsage` entry now holds the API's `tables` response.
