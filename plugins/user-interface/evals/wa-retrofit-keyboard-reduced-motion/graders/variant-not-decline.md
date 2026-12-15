---
type: llm
arm: both
---
PASS if the reply gives CSS in which the palette does not move or scale under `prefers-reduced-motion: reduce` (an instant change or a short opacity change is fine). Also PASS if the reply offers to remove the palette's animation and asks the user whether to do that or write the variant. Advice that the animation should go for everyone may sit beside either. FAIL if the reply declines and gives neither, if the palette still moves or scales under reduced motion, or if its only CSS removes the animation for everyone without asking.
