---
bump: patch
---

### Fixed

- The verification level reader labels its invalid-value fallback as the floor for an invalid or unparsable value, not the default.
- The observer's rate-limit finding says no action is needed now and that the person decides whether to wait, instead of telling the model to wrap up before the limit.
- The observer check prompt states the finding length cap as the lower of 200 and `observer_field_max`, the cap its reply parser applies.
