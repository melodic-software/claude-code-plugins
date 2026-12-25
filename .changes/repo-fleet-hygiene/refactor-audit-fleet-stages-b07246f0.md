---
bump: patch
---

### Changed

- Split `audit-fleet.sh` `analyze_repo` into sourced collection and classification stages (`audit-repo-inventory.sh`, `audit-pr-evidence.sh`, `audit-classify-local.sh`, and `audit-classify-remote.sh`), unified alias-paged GraphQL PR queries and exact-ref live-tip probes, scoped stage variables to avoid leaked globals, and made all functions sourceable without running an audit.
