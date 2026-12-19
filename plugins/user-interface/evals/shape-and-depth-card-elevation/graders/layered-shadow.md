---
type: llm
arm: both
---
PASS only if the reply's light-theme card gets its depth from a `box-shadow` (directly or through a
custom property) made of two or more comma-separated shadow layers, and the solid `1px solid #e0e0e0`
depth border is removed or replaced (a 1px spread ring inside the shadow stack counts as its
replacement), and the shadow of the card at rest is a light one. FAIL if the card keeps the solid
border as its depth cue, uses a single shadow layer, or the reply contains no CSS. FAIL too if the
card at rest takes a heavy shadow, however many layers it has: one of the largest steps of a utility
framework's ramp (such as Tailwind's `shadow-xl` or `shadow-2xl`), or a hand-written layer about as
far offset and blurred as those (20px or more down with 25px or more of blur). A heavier shadow on
hover is not a failure.
