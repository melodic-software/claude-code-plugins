---
bump: patch
---

### Fixed

- Not relevant, on a receipt or with `/observer not-relevant`, acts on the finding that was shown when it was pressed. Before, a newer finding that replaced it while the answer was still reading the not-relevant list was marked and cleared instead. The pressed finding joins the not-relevant list, and a second press no longer records the answer twice.
- The observer reference lists every way a finding leaves the auto-send queue: delivery at the next main turn's start, Not relevant, a `resolved: yes` check, and dropping the whole queue. Send, Dispute and Dismiss take a finding out of a batch held to the turn's end or held for a follow-up.
