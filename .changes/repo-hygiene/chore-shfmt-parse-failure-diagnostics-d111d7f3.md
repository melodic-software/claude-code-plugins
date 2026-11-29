---
bump: patch
---

### Changed

- The shfmt-parse refusal now tells a real timeout (status 142) from a lost exit status (254) or a signal death, and names the status and elapsed ms. The verdict is unchanged.
