---
bump: patch
---

### Fixed

- `lib/publish-gate.mjs`: the publish gate also flags a secret assigned to a name that ends in a key word, such as `api_token`, `sessionToken`, `testApiKey` or `CRM_TOKEN`, when the quoted value looks random (Shannon entropy above 3.5, not letters and separators only). The telemetry body gate refuses such a body, as it already refuses a password or secret assignment.
