---
bump: none
---

No release: the shared test helper clears `GHX_READ_WRAPPER`, and the three suites that pin `SOURCE_CONTROL_GH` themselves clear it too, so every source-control bash suite calls its stub gh instead of a host read wrapper; test-only change.
