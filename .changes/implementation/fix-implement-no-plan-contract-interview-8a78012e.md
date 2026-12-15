---
bump: patch
---

### Fixed

- **`/implementation:implement` stops for an interview when a change sets a contract and no plan exists.** Without an approved plan, a change that adds types, public contracts, module boundaries, or cross-cutting scope now stops before any `Write` or `Edit` and tells the user to lock the contract with `/planning:interview` first, instead of building the change.
