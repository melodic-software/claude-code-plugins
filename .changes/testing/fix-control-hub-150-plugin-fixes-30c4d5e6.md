---
bump: none
---

Eval-only fix: updated `tv-assertions-never-reach-subject` grader and metadata so they no longer falsely claim `expect(cart.items).toHaveLength(3)` passes whatever `totalCart` does (a mutation of `cart.items.length` would fail it; the actual defect is never asserting `totalCart`'s return value).
