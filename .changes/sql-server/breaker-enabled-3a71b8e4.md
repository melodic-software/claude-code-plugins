---
bump: minor
---

### Added

- `breaker.enabled`, in an environment or in `defaults`, turns the connect circuit breaker off when `false`: every call tries its connect, however many failed before. An environment's own value wins over the default, and a reload judges the key like the breaker's other settings.
