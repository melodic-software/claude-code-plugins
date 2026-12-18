---
bump: patch
---

### Fixed

- `lib/publish-gate.mjs`: the publish gate also flags a secret assigned to a name that ends in a key word, such as `api_token`, `sessionToken`, `testApiKey` or `CRM_TOKEN`, when the quoted value looks random (Shannon entropy above 3.5, not letters and separators only). It is handled like the existing password or secret assignment: a hosted or artifact page stays local, and the leak scan warns on a plain assignment and blocks one hidden by markup or escapes.
