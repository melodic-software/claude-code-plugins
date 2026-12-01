---
bump: minor
---

### Changed

- `browser-extensions` no longer takes an Edge extension's manifest at its word. For an Edge extension recorded as not from the store whose manifest names the Edge Add-ons or Chrome Web Store update endpoint, the check asks that store's update service, in one batched request per store, whether it lists the id. Listed counts as from the store; unlisted, or a lookup that fails, stays flagged with the reason. The two store hosts join the egress allowlist, and any check that declares `-LogPath` now receives the run log.
