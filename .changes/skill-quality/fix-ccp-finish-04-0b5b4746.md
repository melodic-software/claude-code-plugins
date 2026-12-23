---
bump: patch
---


### Changed

- `check-skill.sh` counts the listing cap in code points in every locale, finds `metadata.category` at any position and ends a code fence only at a line with the same marker, at least the opening length and no other text, and does not take a one-line code span in three backticks for a fence; `measure-invocation.sh` treats a quoted `disable-model-invocation: "true"` as true.
