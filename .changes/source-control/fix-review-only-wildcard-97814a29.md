---
bump: patch
---

### Fixed

- `babysit-prs` sends a Dependabot update to review when the policy lists `*` for its ecosystem and folder, and matches .NET SDK updates to their `dotnet-sdk` entries. It could merge both on a green check alone.
