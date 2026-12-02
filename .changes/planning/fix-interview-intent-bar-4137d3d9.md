---
bump: patch
---

### Fixed

- `/planning:interview` asks the variation-intent question in the first decision round after the quality bar is settled, and the acceptance-criteria coverage prompt in the first decision round with a criterion known, instead of holding them for a later round that never came. A prototype's intent question is one line ("Shopify only, kept specific?"), with quality requirements stated as deferred in the same round.
- `/planning:interview` runs in full, quality bar and round format included, when the user asks for the interview on a change the entry gate would skip.
