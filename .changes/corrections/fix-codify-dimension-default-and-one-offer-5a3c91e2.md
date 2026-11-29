---
bump: patch
---

### Fixed

- `/corrections:codify findings` treats a `## By dimension` heading as a default: a row whose own text names a class, such as a formatting rule or a banned API, takes that class's rung. Only rule-id and rule-family rows fix the rung.
- A codify proposal offers the cleanup of existing violations or the ratchet, never both, and reports a check that fails on the current code only because of those violations as pending that offer.
- The `ratchet_offer` report line has one fixed shape, `ratchet_offer: <true|false> (<path, else layer>)`.
