---
bump: patch
---

### Changed

- `/user-interface:audit` judges against a high craft bar instead of defaulting to flagging, so it no longer leans toward findings over the approval its `What earns approval` section allows. A finding against a rule its concern spoke tags still takes that tag as its severity after the code at its `path:line` is confirmed.
- `/user-interface:write-css` no longer carries a maintainer eval note in its always-on rules; the rules and their `css.rules.disable` switch are unchanged.
