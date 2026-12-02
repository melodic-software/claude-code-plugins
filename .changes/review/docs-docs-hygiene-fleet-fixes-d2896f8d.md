---
bump: patch
---

### Changed

- `/review:setup apply`: the defaults, diff, convention-home offer and verify steps now live in the shared `reference/setup-apply.md`, which the skill follows.
- The architecture-guardian, code-reviewer and security-reviewer agents read `REVIEW.md`, its citations and the subscribed standards layers through the shared `context/review-criteria-reading.md`; every agent now reads subscribed layers the same way.
- Five review agents state the `opus` pin's reason once, citing ADR 0045's fan-out guard.
- The shared rendered-view and standards-contract copies gain a `## Contents` block.
- Links into another skill's files drop the heading anchor and name the section in prose, so a heading rename in that skill breaks no link.
