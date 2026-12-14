---
bump: patch
---

### Fixed

- **`/education:setup` describes `verification` and `verification_skills`.** `docs/conventions/education.yaml` is the only place to set them, and `verification_skills` takes an indented map, instead of the apply script refusing any map.
