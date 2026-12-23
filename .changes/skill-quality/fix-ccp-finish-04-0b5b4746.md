---
bump: patch
---


### Changed

- `check-skill.sh` counts the listing cap in code points in every locale, finds `metadata.category` at any position and ends a code fence only at a line with the same marker, at least the opening length and no other text; `measure-invocation.sh` treats a quoted `disable-model-invocation: "true"` as true.
