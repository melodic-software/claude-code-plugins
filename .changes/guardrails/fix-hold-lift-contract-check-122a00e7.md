---
bump: patch
---

### Fixed

- The command that `merge-guard` asks for now lifts a `needs-human` hold. It accepts a failed `PR Check Contract`, which that label itself causes, and a failed review verdict that waits for the owner. The other hold labels keep the stricter check.
