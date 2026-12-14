---
bump: minor
---

### Changed

- An observer finding that auto-send has sent or queued shows on the band as a receipt, `◆ observer · sent · <tier word> · <category> · <finding>` (or `queued`; the tier word is described below), with only `6` Not relevant and `8` Details. Not relevant records a `not_relevant` row, adds the finding to the not-relevant list, appends a `Not relevant` line to its running-retro ledger entry, takes it out of the queue and clears the receipt. `/observer details` prints the shown finding, and `/observer not-relevant` answers it as the button does.
- The band shows each finding's tier in a word and in color: `urgent` in the theme's warning color for route `now`, no word and the text color for `next`, `minor` dimmed for `digest`, and dim for `band`. Harness findings are dim with no word at every route.
- The row of answers after Dismiss appears only after dismissing a finding that was not sent or queued. Close moves from `9` to `c`, so no button sits on `9`, and the row's icon is dim.
- Fix lines read `Fix (this session): <how>`, `Fix (dedicated session): <how>: <command>` or `Fix (file an issue): <how>` in the agent note, the ledger, the band and the digest item. The Details view labels `Rule:` and `Evidence:` in sentence case, and its cost line reads `<n> checks this session; /observer for cost`.
