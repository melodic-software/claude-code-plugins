---
bump: patch
---

### Fixed

- `startup-items` reads a StartupApproved value whose first byte is `0x04` as enabled instead of `unknown`. On one host, Explorer launched both such entries (Windows Security's tray icon and the Realtek audio service) at logon, which it does only for an enabled entry. Other undecoded bytes, such as `0x01`, stay `unknown` with their raw value.
