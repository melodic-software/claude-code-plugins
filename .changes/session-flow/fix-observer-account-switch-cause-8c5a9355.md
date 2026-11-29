---
bump: patch
---

### Fixed

- Observer harness checks: a cache rewrite that follows an account (organization) switch is recorded with the cause `account-switch` and no longer shown as a prefix-change cache miss. At each main-thread turn's end the observer reads only the transcript's new lines for its latest `credential_org` entry and compares the organization id in memory; the id is never recorded, and an unreadable transcript leaves the cause a prefix change.
