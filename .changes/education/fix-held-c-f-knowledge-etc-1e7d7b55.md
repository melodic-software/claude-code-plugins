---
bump: patch
---

### Fixed

- **`/education:teach` HTML lessons can delegate to `/user-interface:design`** or another enabled frontend-design skill, instead of saying none ships in this marketplace.
- **`/education:setup` describes `verification` and `verification_skills`.** `docs/conventions/education.yaml` is the only place to set them, and `verification_skills` takes an indented map, instead of the apply script refusing any map.
