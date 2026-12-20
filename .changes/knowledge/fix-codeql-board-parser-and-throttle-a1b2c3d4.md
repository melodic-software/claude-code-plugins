---
bump: patch
---

### Fixed

- Write `acquire-throttle.js` slot `pid` files exclusively (`flag: "wx"`, `mode: 0o600`) to satisfy CodeQL `js/insecure-temporary-file`.
