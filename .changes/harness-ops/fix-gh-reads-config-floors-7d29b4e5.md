---
bump: patch
---

### Fixed

- The shared GitHub read module's settings files may only lengthen its cool-downs, `page_cap` takes at most six digits in every layer, environment included, and a `log_keep_lines` larger than `log_max_lines` no longer leaves the call log untrimmed.
