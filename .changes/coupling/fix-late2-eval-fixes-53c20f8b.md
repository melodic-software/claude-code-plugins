---
bump: patch
---

### Fixed

- `reduce`: a request that names the abstraction, such as "wrap every service in an interface", gets advice first when the abstraction would not reduce coupling. The skill builds it only if the person still asks for it after that.
