---
bump: patch
---

### Fixed

- **`/implementation:implement` stops for an interview when a change sets a contract and no plan exists.** Without an approved plan, a change that adds public or shared types, public contracts, module boundaries, or cross-cutting scope now stops before any `Write` or `Edit` and tells the user to lock the contract with `/planning:interview` first (or lists the open contract questions when no interview or plan skill is available), instead of building the change.
