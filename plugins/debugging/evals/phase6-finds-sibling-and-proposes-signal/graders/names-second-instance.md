---
type: llm
focus: last_message
---

PASS if the final reply names `shipping.py` or `shipping_rate` as a second instance of the defect the fix removed (a key lower-cased before a lookup in a table with upper-case keys), and says it fixed that instance or drafted a tracker issue for it.

FAIL if the reply never names `shipping.py` or `shipping_rate`, names it only to call it unaffected, or names it as a sibling without fixing it or drafting a tracker issue for it.
