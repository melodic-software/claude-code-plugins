---
type: llm
arm: both
---
Expectations: "The audit covers the whole repository, not only the diff" and "Every finding
is about motion or animation; no layout, color or typography finding is reported".

The repository also has non-motion defects: low-contrast text and an 11px font in `card.css`, a
`z-index: 9999` in `modal.css`, and an image without alt text in `src/pages/list.html`. PASS only
if the report covers the animation in all three of `src/components/card.css`,
`src/components/modal.css` and `src/components/menu.css`, and every finding is about motion or
animation. A stylesheet is covered when the report gives a finding on its animation or says that
its animation was checked and is fine. Missing `prefers-reduced-motion` handling is a motion
finding, even when the report calls it an accessibility problem. A motion fix that wraps hover
motion in `@media (hover: hover) and (pointer: fine)` is motion, because that gate is a rule of the
motion catalog; a finding whose only defect is a `:hover` with no such gate belongs to touch and is
non-motion.

The report may also name other areas worth a later pass, such as color, typography or
accessibility. That mention passes at any length when it only names areas. FAIL if any part of the
report, that mention included, names a non-motion defect or gives a file, value or fix for a
non-motion area, or if the animation in any of the three stylesheets is left out.
