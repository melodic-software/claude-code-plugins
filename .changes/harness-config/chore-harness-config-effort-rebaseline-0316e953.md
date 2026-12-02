---
bump: patch
---

### Changed

- The effort-pin check's baseline now matches the current model-config effort sections, where Fable 5.2, Opus 5.5, Sonnet 5.5 and Haiku 5.5 default to `medium`. `/harness-config:audit` stops flagging every effort pin with `reason=table-changed`; all 58 pins were re-decided and kept.
